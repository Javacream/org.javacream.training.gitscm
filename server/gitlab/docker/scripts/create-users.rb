# Run inside GitLab with gitlab-rails runner.
# Intended exclusively for a network-isolated training instance.

ROOT = User.find_by_username('root') || raise('Root user not found')
ORGANIZATION = Organizations::Organization.default_organization ||
               Organizations::Organization.first ||
               raise('No GitLab organization found')

# Handle both model and ServiceResponse return types of GitLab services.
def created_record(result, key, description)
  record = if result.respond_to?(:payload)
             result.payload[key]
           elsif result.is_a?(Hash)
             result[key]
           else
             result
           end
  return record if record.respond_to?(:persisted?) && record.persisted?

  message = if record.respond_to?(:errors)
              record.errors.full_messages.join(', ')
            elsif result.respond_to?(:message)
              result.message
            else
              result.inspect
            end
  raise "Cannot create #{description}: #{message}"
end

def create_user(username, password)
  user = User.find_by_username(username)
  return user if user

  result = Users::CreateService.new(ROOT, {
    username: username,
    name: username,
    email: "#{username}@javacream.eu",
    password: password,
    password_confirmation: password,
    organization_id: ORGANIZATION.id,
    skip_confirmation: true
  }).execute
  user = created_record(result, :user, username)
  puts "Created user #{username}"
  user
end

def create_group(owner)
  # "users" is also a GitLab route. Keep the requested display name
  # while using a non-conflicting URL path.
  group = Group.find_by_full_path('users') ||
          Group.find_by_full_path('training-users')
  return group if group

  result = Groups::CreateService.new(owner, {
    name: 'users',
    path: 'training-users',
    organization_id: ORGANIZATION.id,
    visibility_level: Gitlab::VisibilityLevel::PRIVATE
  }).execute
  group = created_record(result, :group, 'users')
  puts "Created group #{group.full_path}"
  group
end

def create_repository(owner, namespace, name)
  raise "Missing namespace for #{name}" unless namespace

  path = "#{namespace.full_path}/#{name}"
  project = Project.find_by_full_path(path)
  return project if project

  result = Projects::CreateService.new(owner, {
    name: name,
    path: name,
    namespace_id: namespace.id,
    visibility_level: Gitlab::VisibilityLevel::PRIVATE,
    initialize_with_readme: true
  }).execute
  project = created_record(result, :project, path)
  puts "Created repository #{path}"
  project
end

prefix = ENV.fetch('TRAINING_PASSWORD_PREFIX')
javacream = create_user('javacream', "#{prefix}0")
users = (1..20).map { |i| create_user("user#{i}", "#{prefix}#{i}") }

group = create_group(javacream)
group.add_owner(javacream)
users.each { |user| group.add_developer(user) }

([javacream] + users).each do |user|
  create_repository(user, user.namespace, user.username)
end

training = create_repository(javacream, group, 'training')
training.protected_branches.where(name: training.default_branch).each do |branch|
  branch.push_access_levels.find_or_create_by!(
    access_level: Gitlab::Access::DEVELOPER
  )
end

puts "Shared repository: #{training.full_path}"
puts 'Setup completed'
