# brewbase-web (C10-LAB12 template)

A tiny static Brewbase menu page. `menu.json` is the content; `build.py` renders `dist/`; `smoke.py` checks a published site.

- Tests: `python -m unittest discover -s tests -v`
- Build: `python build.py dist`
- Smoke check: `python smoke.py dist`

The workflow in `.github/workflows/pipeline.yml` runs the tests and a build on every pull request and push to main. Pushing a tag
such as `v1.0.0` publishes the site to GitHub Pages and then smoke-checks the live URL. The built-file smoke check is deliberately not
run before deploy: it runs against the live site after deploy.
