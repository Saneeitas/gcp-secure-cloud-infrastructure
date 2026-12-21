#!/usr/bin/env bash
# Startup script: install Google Cloud Ops Agent and forward the systemd
# journal (including sshd authentication events) to Cloud Logging.
set -euo pipefail

if ! systemctl is-active --quiet google-cloud-ops-agent; then
  curl -sSfo /tmp/add-google-cloud-ops-agent-repo.sh \
    https://dl.google.com/cloudagents/add-google-cloud-ops-agent-repo.sh
  bash /tmp/add-google-cloud-ops-agent-repo.sh --also-install
fi

cat > /etc/google-cloud-ops-agent/config.yaml <<'EOF'
logging:
  receivers:
    journald:
      type: systemd_journald
  service:
    pipelines:
      security:
        receivers: [journald]
EOF

systemctl restart google-cloud-ops-agent
