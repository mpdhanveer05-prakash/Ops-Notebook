# C11-L09 Worker CI on Bitbucket with a self-hosted runner: reference solution

The reference `bitbucket-pipelines.yml` is in `labs/LAB09_Worker_CI_On_Bitbucket_With_A_Self_Hosted_Runner/`.

## Pipeline structure

```yaml
image: python:3.12-slim

definitions:
  caches:
    pip-venv: .venv

pipelines:
  pull-requests:
    '**':
      - parallel:
          - step:
              name: Lint (ruff)
              runs-on: self.hosted
              caches: [pip-venv]
              script:
                - python -m venv .venv && . .venv/bin/activate
                - pip install ruff
                - ruff check .
                - ruff format --check .
          - step:
              name: Type check (mypy)
              runs-on: self.hosted
              caches: [pip-venv]
              script:
                - python -m venv .venv && . .venv/bin/activate
                - pip install mypy
                - mypy --strict worker/
      - step:
          name: Unit tests (pytest)
          runs-on: self.hosted
          caches: [pip-venv]
          script:
            - python -m venv .venv && . .venv/bin/activate
            - pip install pytest pytest-cov
            - pytest worker/ --cov=worker --cov-fail-under=70

  default:
      - parallel:
          - step:
              name: Lint
              runs-on: self.hosted
              caches: [pip-venv]
              script:
                - python -m venv .venv && . .venv/bin/activate
                - pip install ruff && ruff check .
          - step:
              name: Type check
              runs-on: self.hosted
              caches: [pip-venv]
              script:
                - python -m venv .venv && . .venv/bin/activate
                - pip install mypy && mypy --strict worker/
      - step:
          name: Test
          runs-on: self.hosted
          caches: [pip-venv]
          script:
            - python -m venv .venv && . .venv/bin/activate
            - pip install pytest && pytest worker/
      - step:
          name: Build image
          runs-on: self.hosted
          script:
            - docker build -t worker:$BITBUCKET_COMMIT .
      - step:
          name: Record deployment to test
          deployment: test
          runs-on: self.hosted
          script:
            - echo "Deployed $BITBUCKET_COMMIT to test"
```

## Marking the lab

- Pull-request pipeline triggers on a PR; a planted type error (wrong return type annotation) fails the mypy step with a type error message.
- The main pipeline (`default:`) runs and shows a deployment record in the Deployments dashboard.
- The build-minutes counter for the workspace does not increase when jobs run on the self-hosted runner.
- The parallel lint and mypy steps run at the same time (visible in the pipeline graph).
