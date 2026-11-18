# C11-L08 React pipeline on GitLab with a local runner: reference solution

The reference `.gitlab-ci.yml` and runner registration commands are in `labs/LAB08_React_Pipeline_On_GitLab_With_A_Local_Runner/`.

## Pipeline structure

```yaml
workflow:
  rules:
    - if: '$CI_PIPELINE_SOURCE == "merge_request_event"'
    - if: '$CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH'

stages: [lint, test, build, smoke, publish]

variables:
  NODE_VERSION: "22"
  IMAGE_NAME: registry.gitlab.com/$CI_PROJECT_PATH/web

cache:
  key:
    files: [web/package-lock.json]
  paths: [web/node_modules/]

lint:
  stage: lint
  image: node:22-alpine
  script:
    - cd web && npm ci && npm run lint

test:
  stage: test
  image: node:22-alpine
  script:
    - cd web && npm ci && npm run test:unit
  artifacts:
    reports:
      junit: web/test-results/junit.xml
    when: always

build:
  stage: build
  image: node:22-alpine
  script:
    - cd web && npm ci && npm run build
  artifacts:
    paths: [web/dist/]
    expire_in: 1 hour

smoke:
  stage: smoke
  image: mcr.microsoft.com/playwright:v1.44.0-jammy
  services:
    - name: nginx:alpine
      alias: web-server
  script:
    - cp -r web/dist /usr/share/nginx/html
    - npx playwright test --reporter=junit
  artifacts:
    reports:
      junit: playwright-results/results.xml
    paths: [playwright-report/]
    when: always

publish:
  stage: publish
  image: docker:27
  services: [docker:27-dind]
  rules:
    - if: '$CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH'
  script:
    - docker login -u gitlab-ci-token -p $CI_JOB_TOKEN registry.gitlab.com
    - docker build -t $IMAGE_NAME:$CI_COMMIT_SHORT_SHA web/
    - docker push $IMAGE_NAME:$CI_COMMIT_SHORT_SHA
```

## Runner registration (Docker executor)

```bash
gitlab-runner register \
  --non-interactive \
  --url https://gitlab.com \
  --token <runner-token-from-ui> \
  --executor docker \
  --docker-image node:22-alpine \
  --description "local-docker-runner" \
  --tag-list "local-docker"
```

## Marking the lab

- MR pipeline runs; no duplicate branch pipeline appears.
- `dist/` artifact appears on the pipeline page and is downloadable.
- JUnit report appears in the test job's summary.
- The image is listed in the GitLab container registry with the commit SHA tag.
- Running `docker run --rm -p 8080:80 <image>` and visiting `http://localhost:8080` serves the Brewbase menu.
- A planted failing Vitest test fails the `test` job with a clear annotation.
