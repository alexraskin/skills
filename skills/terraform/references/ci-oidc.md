# CI deploys with OIDC

CI never holds long-lived cloud keys. It exchanges the CI provider's OIDC token for short-lived credentials, one deploy identity per env, set up by the `bootstrap/` root.

Most clouds support this: AWS (IAM OIDC provider + role), GCP (Workload Identity Federation), Azure (federated credentials), OCI (identity domain token exchange). Providers that only issue static API tokens (most DNS registrars, many SaaS providers) can't use it: store their token as a CI secret scoped to the deploy environment, with the narrowest permissions the provider offers.

## CI job

One CI environment per target env (GitHub: an environment with vars for the identity to assume), OIDC token permission enabled (`id-token: write`), and `TF_ENV: <env>`. The job authenticates, then runs `mise run tf:init`, `tf:plan`, `tf:apply`. GitHub Actions with AWS:

```yaml
- uses: jdx/mise-action@v5
- uses: aws-actions/configure-aws-credentials@v6
  with:
    role-to-assume: ${{ vars.AWS_ROLE_ARN }}
    aws-region: ${{ vars.AWS_REGION }}
- run: mise run tf:init
- run: mise run tf:plan
- run: mise run tf:apply
```

Other clouds swap the auth step for their official action (`google-github-actions/auth`, `azure/login`). Check the latest major of each action before copying.

## Bootstrap

- One deploy identity per env, named `ci-deploy-<project>-<env>`. The name sits outside the `<project>-<env>-*` prefix so the identity can't edit its own permissions.
- Trust the existing OIDC provider/pool if the account has one (look it up with a data source); create it only if not.
- Restrict trust to the repo **and** the environment, never the repo alone. Read the exact subject format from the CI provider rather than assuming it. On GitHub: `gh api repos/<owner>/<repo>/actions/oidc/customization/sub`. The default is `repo:<owner>/<repo>:environment:<env>`; with `use_immutable_subject: true` it is `repo:<owner>@<owner_id>/<repo>@<repo_id>:environment:<env>`. A mismatch fails at token exchange. Store the prefix as a bootstrap variable, defaulting to what that call returned, with a comment naming the command.

## Deploy permissions

Grant least privilege for everything the stack touches. Never "all actions on all resources" for a service. Pin account/project and region in resource identifiers. Before writing a policy, read the provider's reference for which actions accept resource scoping and which conditions exist. Don't guess.

Scope each resource by the first method that works:

1. **By name**, when the resource identifier contains the name: `<project>-<env>-*`. This is why every name derives from `local.name`.
2. **By exact ID**, for existing resources whose ID is known (a DNS zone from tfvars, a shared network).
3. **By tag/label**, for resources that only get generated IDs. Allow create only when the request carries the `Project`/`Environment` tags, allow mutate only when the resource already carries them, and block retagging into another env. Not every action supports tag conditions; check per action.
4. **Unscoped only when nothing else works** (account-level reads, untaggable resources). List exact actions, never a wildcard, and comment the gap. Restrict region where the provider allows it.

State access: read/write only on `<project>/<env>/*` in the state backend, plus listing restricted to that prefix.

### Identity management is the escalation path

If the stack creates identities for its own workloads (function execution roles, service accounts), the deploy identity can create them only:

- within the `<project>-<env>-*` name prefix,
- with a permissions boundary (or the provider's equivalent) that bootstrap creates and the deploy identity can't modify or remove,
- with role-passing/impersonation restricted to that prefix and to the services that need it.

It must never create users or long-lived keys, or modify `ci-deploy-*` identities. Without these limits, the deploy identity can create an admin and become it.

### Verify

- Lint policies with the provider's analyzer if it has one (AWS: `aws accessanalyzer validate-policy`).
- Before tightening an existing identity to tag scoping, confirm live resources already carry the tags, or it locks itself out.
- After applying, run plan + apply + deploy. On a permission error, find the denied action in the provider's audit log and add it to the narrowest statement that fits.
