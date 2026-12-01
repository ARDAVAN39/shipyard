# Jenkins with everything the shipyard pipeline needs, configured entirely from casc.yaml:
# no setup wizard and no clicking through the UI.
FROM jenkins/jenkins:lts-jdk21

USER root

# Build tools: Maven, ShellCheck, jq, and the Docker CLI (it talks to the host's Docker daemon
# through the mounted socket, so builds run as sibling containers, not Docker-in-Docker).
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl gnupg maven shellcheck jq python3-venv \
    && install -m 0755 -d /etc/apt/keyrings \
    && curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc \
    && echo "deb [signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
        > /etc/apt/sources.list.d/docker.list \
    && apt-get update \
    && apt-get install -y --no-install-recommends docker-ce-cli \
    && rm -rf /var/lib/apt/lists/*

# Azure CLI in its own virtual environment, independent of the distribution's packages.
RUN python3 -m venv /opt/azure-cli \
    && /opt/azure-cli/bin/pip install --no-cache-dir azure-cli \
    && ln -s /opt/azure-cli/bin/az /usr/local/bin/az

USER jenkins

COPY --chown=jenkins:jenkins plugins.txt /usr/share/jenkins/ref/plugins.txt
RUN jenkins-plugin-cli --plugin-file /usr/share/jenkins/ref/plugins.txt

COPY casc.yaml /usr/share/jenkins/casc.yaml
ENV CASC_JENKINS_CONFIG=/usr/share/jenkins/casc.yaml \
    JAVA_OPTS="-Djenkins.install.runSetupWizard=false"
