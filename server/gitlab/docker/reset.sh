#!/bin/bash
set -euo pipefail

container=gitlab
mode=preview
case "${1:-}" in
  "") mode=interactive ;;
  --dry-run) ;;
  --yes) mode=reset ;;
  *) echo "Usage: $0 [--dry-run|--yes]" >&2; exit 2 ;;
esac
[[ $# -le 1 ]] || { echo "Too many arguments" >&2; exit 2; }

ruby_code=$(cat <<'RUBY'
# All target users, group and namespaces must exist before any deletion.
mode = ENV.fetch('JAVACREAM_RESET_MODE')
abort('Invalid reset mode') unless %w[preview reset].include?(mode)

root = User.find_by_username('root') || abort('Root account missing')
names = ['javacream'] + (1..20).map { |i| "user#{i}" }
users = names.map do |name|
  user = User.find_by_username(name) || abort("Missing user: #{name}")
  abort("Missing namespace: #{name}") unless user.namespace && user.namespace.full_path == name
  user
end

groups = %w[training-users users].filter_map { |path| Group.find_by_full_path(path) }
abort('Expected exactly one training group (training-users or users)') unless groups.size == 1
group = groups.first
abort('Unexpected training group name') unless group.name == 'users'
abort('Training group owner missing') unless group.members.exists?(user_id: users.first.id, access_level: Gitlab::Access::OWNER)

targets = users.map { |user| [user, user.namespace, user.username] }
targets << [users.first, group, 'training']

targets.each do |_, namespace, name|
  path = "#{namespace.full_path}/#{name}"
  project = Project.find_by_full_path(path)
  abort("Unexpected project namespace: #{path}") if project && project.namespace_id != namespace.id
  puts "#{project ? 'DELETE + RECREATE' : 'CREATE'} #{path}"
end
puts "#{targets.size} target repositories"
exit 0 if mode == 'preview'

# Keep Developers able to push to the shared repository,
# including the initialized default branch. Only the dedicated training group's initial defaults
# are affected; no instance-wide branch policies are modified.
defaults = {
  'allowed_to_push' => [{'access_level' => Gitlab::Access::DEVELOPER}],
  'allowed_to_merge' => [{'access_level' => Gitlab::Access::DEVELOPER}],
  'allow_force_push' => false,
  'developer_can_initial_push' => true
}
group.namespace_settings.update!(default_branch_protection_defaults: defaults)

targets.each do |owner, namespace, name|
  path = "#{namespace.full_path}/#{name}"
  if (project = Project.find_by_full_path(path))
    old_id = project.id
    Projects::DestroyService.new(project, root, {}).execute
    if Project.exists?(old_id) || Project.find_by_full_path(path)
      abort("Deletion not completed: #{path}. Check GitLab logs before retrying.")
    end
    puts "Deleted #{path}"
  end

  result = Projects::CreateService.new(owner, {
    name: name,
    path: name,
    namespace_id: namespace.id,
    visibility_level: Gitlab::VisibilityLevel::PRIVATE,
    initialize_with_readme: true
  }).execute
  project = if result.respond_to?(:payload)
              result.payload[:project]
            elsif result.is_a?(Hash)
              result[:project]
            else
              result
            end
  unless project.respond_to?(:persisted?) && project.persisted?
    message = project.respond_to?(:errors) ? project.errors.full_messages.join(', ') : result.inspect
    abort("Cannot recreate #{path}: #{message}")
  end
  abort("Unexpected project path: #{project.full_path}") unless project.full_path == path
  abort("Repository was not initialized: #{path}") if project.repository.empty?
  abort("Initial README.md missing: #{path}") unless project.repository.blob_at(project.default_branch, "README.md")
  puts "Recreated #{path} with README.md"
end
puts 'Reset completed: 22 repositories with initial README.md.'
RUBY
)

run_reset() {
    docker exec -e "JAVACREAM_RESET_MODE=$1" "$container" gitlab-rails runner "$ruby_code"
}

if [[ "$mode" == preview ]]; then
    run_reset preview
    exit 0
fi
if [[ "$mode" == interactive ]]; then
    run_reset preview
    echo
    echo "WARNING: All commits, branches, issues, merge requests and project-specific settings of these projects will be permanently deleted."
    read -r -p "Type RESET to continue: " confirmation
    [[ "$confirmation" == RESET ]] || { echo "Cancelled."; exit 1; }
fi

run_reset reset
