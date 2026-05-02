# IAM Hardening — Before the User Study

Replace `AmazonBedrockFullAccess` on `active-backend-role` with the custom
least-privilege policy below. This limits blast radius if the role is ever
compromised.

## Custom policy JSON

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "bedrock:InvokeModel",
        "bedrock:InvokeModelWithResponseStream"
      ],
      "Resource": [
        "arn:aws:bedrock:<region>::foundation-model/us.anthropic.claude-sonnet-4-5-20250929-v1:0",
        "arn:aws:bedrock:<region>::foundation-model/us.anthropic.claude-haiku-4-5-20251001-v1:0",
        "arn:aws:bedrock:<region>::foundation-model/amazon.titan-embed-text-v2:0"
      ]
    }
  ]
}
```

Replace `<region>` with the deployment region (e.g. `eu-central-1`).

## Steps

1. IAM → Policies → Create policy → JSON tab → paste the above.
2. Name it `active-backend-bedrock-policy`.
3. IAM → Roles → `active-backend-role` → Permissions tab.
4. Detach `AmazonBedrockFullAccess`.
5. Attach `active-backend-bedrock-policy`.
6. Verify from the EC2 box — this should SUCCEED (actual model invocation):
   ```bash
   aws bedrock-runtime invoke-model \
     --model-id us.anthropic.claude-haiku-4-5-20251001-v1:0 \
     --body '{"anthropic_version":"bedrock-2023-05-31","max_tokens":10,"messages":[{"role":"user","content":"ping"}]}' \
     --cli-binary-format raw-in-base64-out \
     /tmp/out.json && cat /tmp/out.json
   ```
7. This should FAIL (not in the policy — broad list access):
   ```bash
   aws bedrock list-foundation-models --region <region>
   ```
