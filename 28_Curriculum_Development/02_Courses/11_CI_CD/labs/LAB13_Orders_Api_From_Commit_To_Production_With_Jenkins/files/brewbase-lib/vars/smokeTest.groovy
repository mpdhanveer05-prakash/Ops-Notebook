// Wait for a service, then check that /version reports the digest that was deployed.
// Usage: smokeTest(url: 'http://192.168.56.11:8081', expectDigest: ref.digest)
def call(Map cfg) {
  retry(6) {
    sleep time: 5, unit: 'SECONDS'
    sh "curl -fsS ${cfg.url}/healthz"
  }
  String body = sh(script: "curl -fsS ${cfg.url}/version", returnStdout: true).trim()
  echo "version endpoint answered: ${body}"
  if (!body.contains(cfg.expectDigest)) {
    error "smoke test failed: ${cfg.url}/version does not report ${cfg.expectDigest}"
  }
}
