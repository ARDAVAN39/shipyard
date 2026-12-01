# shipyard

[![CI](https://github.com/ARDAVAN39/shipyard/actions/workflows/ci.yml/badge.svg)](https://github.com/ARDAVAN39/shipyard/actions/workflows/ci.yml)

A Jenkins delivery pipeline that builds, tests and scans a Spring Boot service, then releases it to
**Azure Container Apps** with a **blue-green deployment**: the new version is tested on its own URL
before any user reaches it, and traffic moves back automatically if the release fails. The Azure
infrastructure is written in **Bicep**, and Jenkins itself is configured as code.

The service is deliberately small. The subject of this repository is the path from a commit to
production.

## The pipeline

```mermaid
flowchart LR
    commit([commit]) --> build[Build and test<br/>Maven]
    build --> lint[Check deploy scripts<br/>ShellCheck]
    lint --> image[Build image<br/>tagged version-commit-build]
    image --> scan[Scan image<br/>Trivy]
    scan --> push[Push to<br/>Azure Container Registry]
    push --> staging[Deploy to staging<br/>blue-green]
    staging --> approve{{Approve<br/>production}}
    approve --> prod[Deploy to production<br/>blue-green]
```

Every change runs the stages up to the image scan; they only need Docker. With the `DEPLOY`
parameter the pipeline pushes the image, releases it to staging, waits for a person to approve,
and releases **the same image** to production. Nothing is rebuilt between environments.

A second job, `shipyard-rollback`, moves an environment back to its previous revision in seconds.

## How a release works

Container Apps can run several revisions of an app side by side, each with its own URL. The
release script, [`scripts/deploy.sh`](scripts/deploy.sh), uses that:

```mermaid
sequenceDiagram
    participant J as Jenkins
    participant A as Container App
    participant U as Users
    Note over A,U: users are on blue (current revision)
    J->>A: pin 100% of traffic to blue
    J->>A: create green with the new image (0% traffic)
    J->>A: wait until green is healthy
    J->>A: smoke test green on its own revision URL
    alt green fails
        J->>A: deactivate green (users never saw it)
    else green passes
        J->>A: move 100% of traffic to green
        J->>A: smoke test the public URL
        alt public URL fails
            J->>A: move traffic back to blue, deactivate green
        end
    end
    Note over A: blue stays running for a quick rollback
```

The smoke test does more than check health. It reads `/api/info` and checks that the answering
instance runs **the commit that was just built**. An old revision that is still up therefore
cannot pass the test by mistake.

## Repository layout

```
app/                    the service: Spring Boot, /api/info and health probes
Jenkinsfile             the release pipeline
Jenkinsfile.rollback    the rollback job
scripts/                deploy.sh, smoke-test.sh, rollback.sh: plain bash, usable outside Jenkins
tests/                  bats tests for the scripts, with fake az and curl commands
infra/                  Bicep: shared registry, and one environment per resource group
jenkins/                Jenkins image, plugins and configuration as code
.github/workflows/      CI for this repository
```

## Run Jenkins locally

You need Docker.

```bash
export JENKINS_ADMIN_PASSWORD=<choose one>
export DOCKER_GID=$(stat -c %g /var/run/docker.sock)   # Docker Desktop on macOS/Windows: 0
docker compose -f jenkins/compose.yaml up --build
```

Open <http://localhost:8081>, sign in as `admin`, and run the `shipyard` job. Jenkins comes up
fully configured from [`jenkins/casc.yaml`](jenkins/casc.yaml): users, security, credentials and
both jobs. There is no setup wizard and no manual configuration. Without Azure credentials the job
runs build, test, image and scan, and skips the deploy stages.

## Deploy to Azure

The commands below set everything up with the Azure CLI. Use your own globally unique registry
name.

```bash
ACR_NAME=<unique registry name>
SUBSCRIPTION=$(az account show --query id -o tsv)

# 1. shared registry
az group create --name rg-shipyard-shared --location westeurope
az deployment group create --resource-group rg-shipyard-shared \
  --template-file infra/shared.bicep --parameters registryName=$ACR_NAME

# 2. a first image, so the environments have something to run
mvn -f app/pom.xml -B package
docker build --build-arg GIT_COMMIT=$(git rev-parse --short=7 HEAD) -t $ACR_NAME.azurecr.io/shipyard-service:bootstrap app
az acr login --name $ACR_NAME && docker push $ACR_NAME.azurecr.io/shipyard-service:bootstrap

# 3. staging and production
for env in staging production; do
  az group create --name rg-shipyard-$env --location westeurope
  ACR_NAME=$ACR_NAME IMAGE=$ACR_NAME.azurecr.io/shipyard-service:bootstrap \
    az deployment group create --resource-group rg-shipyard-$env --parameters infra/$env.bicepparam
done

# 4. an identity for the pipeline, allowed to change only these two environments and push images
az ad sp create-for-rbac --name shipyard-pipeline --role Contributor \
  --scopes /subscriptions/$SUBSCRIPTION/resourceGroups/rg-shipyard-staging \
           /subscriptions/$SUBSCRIPTION/resourceGroups/rg-shipyard-production
az role assignment create --assignee <appId from the previous command> --role AcrPush \
  --scope $(az acr show --name $ACR_NAME --query id -o tsv)
```

Then start Jenkins with `AZURE_CLIENT_ID`, `AZURE_CLIENT_SECRET`, `AZURE_TENANT_ID`,
`AZURE_SUBSCRIPTION_ID` and `ACR_LOGIN_SERVER=$ACR_NAME.azurecr.io` set, and run `shipyard`
with `DEPLOY` checked.

Steps 1 and 3 create role assignments, so they need a person with Owner rights. The pipeline's own
identity cannot change permissions, delete resource groups or touch anything outside these two
environments and the registry.

## Design decisions

**Build once, promote the same image.** The jar is built and tested once, the image is built
once, and production receives the exact image staging ran. A rebuild could pick up different
dependencies or base-image layers.

**Image tags say what is inside.** `1.0.0-3f2a9c1-42` is version, commit and build number. The
commit is also baked into the image and served at `/api/info`, which is how the smoke test tells
the new revision from the old one.

**Releases are blue-green, not in-place.** Users stay on the running revision until the new one is
healthy and has passed its smoke test on its own URL. A failure before the switch costs users
nothing. A failure after it reverts traffic within seconds. The previous revision keeps running,
so a later rollback needs no rebuild either.

**Deployment logic lives in scripts, not in the Jenkinsfile.** `deploy.sh` is plain bash. It can be
run by hand, from another CI system, or in a test. The Jenkinsfile decides *when* things happen;
the scripts decide *how*. The scripts are tested with [bats](https://github.com/bats-core/bats-core)
against fake `az` and `curl` commands that record every call. The tests check the order of
operations, for example that traffic is pinned before the new revision exists and that a failing
revision never receives traffic.

**Security scanning blocks the release.** Trivy reports high and critical vulnerabilities and fails
the build on critical ones that have a fix available. Trivy is pinned to a specific version; a
scanner that changes silently is itself a supply-chain risk.

**No stored registry passwords.** The registry's admin account is disabled. Container Apps pull
with a managed identity that has only the `AcrPull` role; the pipeline pushes using its Entra ID
login.

**Least privilege for the pipeline.** The service principal is Contributor on the two app resource
groups and AcrPush on the registry, and nothing else.

**Staging scales to zero, production does not.** Staging costs almost nothing between releases.
Production keeps one warm replica so real users never wait for a cold start.

**Jenkins is configured as code and tested.** The Jenkins image, its plugins, users, credentials
and jobs come from files in this repository. GitHub Actions builds that image on every push,
validates both Jenkinsfiles with Jenkins' own linter, and runs the pipeline in it.

## Tests

```bash
cd app && mvn verify                 # the service
npx bats@1.13.0 tests/               # deploy, smoke-test and rollback scripts
shellcheck -x scripts/*.sh
bicep lint infra/main.bicep
```

CI ([`.github/workflows/ci.yml`](.github/workflows/ci.yml)) runs all of these, then starts the
Jenkins from `jenkins/` and runs the real pipeline in it.

## Limitations and next steps

- **Not run against a live subscription in CI.** Everything up to the push is exercised on every
  commit, and the Azure calls are covered by the script tests. The real `az` calls only run when
  someone deploys with credentials.
- **Re-applying the Bicep template resets traffic** to "latest revision" and replaces the image
  with the `image` parameter. Pass the currently running image when changing infrastructure, or
  run infrastructure changes through the same blue-green script.
- **Secrets in Jenkins.** The service principal uses a client secret. Workload identity federation
  (OIDC) would remove the long-lived secret, but needs Jenkins to be reachable as an identity
  issuer.
- **Plugins are not version-pinned.** `plugins.txt` takes the latest compatible versions. A
  production Jenkins should pin them and update them deliberately.
- **One region.** Production runs in one Azure region, with no failover.

## Tech stack

Jenkins (declarative pipeline, Configuration as Code, Job DSL) · Azure Container Apps · Azure
Container Registry · Bicep · Azure CLI · Docker · Trivy · Java 21 · Spring Boot 3.5 · Bash · bats ·
ShellCheck · GitHub Actions

## License

[MIT](LICENSE)
