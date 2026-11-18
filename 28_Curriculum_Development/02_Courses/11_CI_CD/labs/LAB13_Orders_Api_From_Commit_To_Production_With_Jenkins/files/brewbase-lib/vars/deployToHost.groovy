// Deploy a digest-pinned image to a Docker Compose host over SSH.
// Usage: deployToHost(host: '192.168.56.11', user: 'deploy', credentialsId: 'staging-ssh', app: 'orders-api', image: ref.pinned(), port: 8081)
def call(Map cfg) {
  ['host', 'user', 'credentialsId', 'app', 'image', 'port'].each { k ->
    if (!cfg[k]) { error "deployToHost: missing '${k}'" }
  }
  if (!cfg.image.contains('@sha256:')) { error "deployToHost: refusing to deploy a tag; pass a digest reference (got ${cfg.image})" }
  writeFile file: 'deploy-compose.sh', text: libraryResource('org/brewbase/deploy-compose.sh')
  sshagent([cfg.credentialsId]) {
    // Not secrets: host, user, app, image and port. Host keys: accept-new trusts the first key it sees; pin known_hosts for real use.
    sh """
      scp -o StrictHostKeyChecking=accept-new deploy-compose.sh ${cfg.user}@${cfg.host}:/tmp/deploy-compose.sh
      ssh -o StrictHostKeyChecking=accept-new ${cfg.user}@${cfg.host} 'bash /tmp/deploy-compose.sh ${cfg.app} ${cfg.image} ${cfg.port}'
    """
  }
}
