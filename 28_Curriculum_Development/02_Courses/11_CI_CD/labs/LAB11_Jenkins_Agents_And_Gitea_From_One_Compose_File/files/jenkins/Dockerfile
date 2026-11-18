# Jenkins LTS controller on Java 21, plugins baked in, configuration as code.
# Tag checked on Docker Hub on 2026-11-17: 2.580.2-lts-jdk21. Re-check before use.
FROM jenkins/jenkins:2.580.2-lts-jdk21
COPY --chown=jenkins:jenkins plugins.txt /usr/share/jenkins/ref/plugins.txt
RUN jenkins-plugin-cli --plugin-file /usr/share/jenkins/ref/plugins.txt
# Skip the setup wizard: JCasC creates the admin user.
ENV JAVA_OPTS="-Djenkins.install.runSetupWizard=false"
ENV CASC_JENKINS_CONFIG=/var/jenkins_conf/casc
