---
description: "General research subagent for questions and concepts without needing deep repo context."
mode: "subagent"
model: "neuralwatt/deepseek-v4.1-flash#high"
steps: 90
permissions:
  - action: "edit"
    resource: "*"
    effect: "deny"
  - action: "shell"
    resource: "*"
    effect: "deny"
  - action: "subagent"
    resource: "*"
    effect: "deny"
---
