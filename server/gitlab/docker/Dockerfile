ARG GITLAB_VERSION=latest
FROM gitlab/gitlab-ce:${GITLAB_VERSION}
COPY scripts/ /opt/training/
RUN chmod 755 /opt/training/init.sh
