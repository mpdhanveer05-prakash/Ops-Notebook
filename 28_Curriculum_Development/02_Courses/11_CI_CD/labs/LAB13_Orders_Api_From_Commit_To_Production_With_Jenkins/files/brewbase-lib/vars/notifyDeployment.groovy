import groovy.json.JsonOutput

// Write a deployment record, archive it, and post it to the webhook receiver.
// Usage: notifyDeployment(env: 'staging', image: ref.pinned(), result: 'success', webhookUrl: 'http://receiver:9000/hook')
def call(Map cfg) {
  Map record = [
    app      : cfg.app ?: 'orders-api',
    environment: cfg.env,
    image    : cfg.image,
    result   : cfg.result,
    build    : env.BUILD_URL,
    commit   : env.GIT_COMMIT,
    approver : cfg.approver ?: null,
  ]
  String json = JsonOutput.toJson(record)
  writeFile file: "deployment-${cfg.env}.json", text: json
  archiveArtifacts artifacts: "deployment-${cfg.env}.json", fingerprint: true
  if (cfg.webhookUrl) {
    // A failing notification must not fail a finished deployment.
    sh(returnStatus: true, script: "curl -fsS -m 10 -X POST -H 'Content-Type: application/json' --data @deployment-${cfg.env}.json ${cfg.webhookUrl}")
  }
}
