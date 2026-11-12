# C06-L16 Knowledge check: answers

1. Run **`yq --version`**. mikefarah's Go yq prints `yq (https://github.com/mikefarah/yq/) version v4.x.y`; the Python wrapper (kislyuk) prints `yq 3.x.y`. It matters because the two have different syntax and options (and v3 of mikefarah's yq differs again), so a script written for one fails or misbehaves with the other. Scripts should check the version before doing anything.

2. `yq '.services.menu.image' compose.yaml`

3. `REPLICAS=5 yq -i '.spec.replicas = env(REPLICAS)' deploy.yaml` - `env()` parses the value as YAML, so it becomes the number 5 (with `strenv()` it would be the string `"5"`). If `REPLICAS` is already a shell variable, `export REPLICAS` first.

4. The `select` *filters* the documents, so only the Service is output; with `-i` the file is rewritten with just the Service and the **Deployment is deleted**. Correct: `yq -i '(select(.kind == "Service") | .spec.type) = "NodePort"' app.yaml` - the selection is inside the left-hand side of the update, and every document is written back.

5. The yq expression changes only values whose **key is `image`** (and, with extra conditions, only strings that start with the orders-api image name), wherever they are in the tree. The sed command changes the text `1.4.2` anywhere: other images on the same version (a sidecar), environment variables, comments, URLs, and even `11.4.2` or `1.4.25` (the dots are regex wildcards too).

6. It loads every document of both files, starts from an empty map and deep-merges each document into it in order, so **values in `b.yaml` override `a.yaml`** while keys that exist only in one file are kept. Lists present in both are **replaced** by `b.yaml`'s list with `*`; use `*+` to append them.

7. `yq -p json -o yaml package.json > package.yaml` (recent v4 versions also detect `.json` input automatically). YAML **comments** (and anchors/aliases, and custom tags) cannot be represented in JSON, so they are lost on the way back.

8. (1) Validate every file first and stop if anything already fails. (2) Copy the files to a temporary directory. (3) Apply narrow, path-based yq updates to the copy, with values passed via `strenv()`. (4) Validate the copy with yamllint, `yq 'true'` and the consumers' own validators. (5) Only if everything passes, copy back the changed files (all or nothing). (6) Review `git diff`, then commit - separately from any pure reformatting.
