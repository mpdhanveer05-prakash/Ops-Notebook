#!/usr/bin/env bash
# RabbitMQ management API helpers, run through a throwaway curl Pod inside the cluster.
MQ_URL="http://brew:lab-only-pass@rabbitmq.brewbase.svc:15672/api"
mq_sh() { # mq_sh 'shell snippet using $MQ_URL'
  kubectl -n brewbase run "mq-$RANDOM" --rm -i --restart=Never --quiet --image=docker.io/curlimages/curl:8.10.1 \
    --env "MQ_URL=$MQ_URL" --command -- sh -c "$1"
}
mq_declare() { mq_sh 'curl -sf -X PUT -H "content-type: application/json" -d "{\"durable\":true}" "$MQ_URL/queues/%2F/order-processing"'; }
mq_publish() { # mq_publish COUNT
  mq_sh "i=0; while [ \$i -lt $1 ]; do curl -sf -X POST -H 'content-type: application/json' -d '{\"properties\":{},\"routing_key\":\"order-processing\",\"payload\":\"order\",\"payload_encoding\":\"string\"}' \"\$MQ_URL/exchanges/%2F/amq.default/publish\" >/dev/null; i=\$((i+1)); done"
}
mq_purge() { mq_sh 'curl -sf -X DELETE "$MQ_URL/queues/%2F/order-processing/contents"'; }
