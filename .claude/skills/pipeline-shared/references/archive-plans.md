# Archive Planning Docs

Archives a shipped feature's documents into `archive/{slug}/`. `pipeline-ship` Step 5 and `commit-and-pr` Step 12 use it. Run it only after the feature's final PR has merged.

`plans/` holds the documents each freeze copied out of the run directory. The run directory holds everything else, and `.gitignore` excludes it, so anything left there is lost when the directory goes.

## Inputs

- `{slug}`: from `plans/spec-{slug}.md`, the run directory name `{YYYY-MM-DD}-{slug}`, or the branch name (`feature/get-variance` → `get-variance`).
- `{run-dir}`: the first match for `.surveycore-workspace/runs/*-{slug}/`. A branch driven by hand has none; steps 2 and 4 then have nothing to do.

## Procedure

1. **Create** `archive/{slug}/`.

2. **Copy the run documents.** Copy, not move: the run directory stays for forensics. Gate logs and `status.md` stay untracked.

   ```bash
   find "$run" -name '*.md' ! -name 'status.md' -print0 |
     while IFS= read -r -d '' f; do
       rel=${f#"$run"/}
       mkdir -p "archive/$slug/$(dirname "$rel")"
       cp "$f" "archive/$slug/$rel"
     done
   ```

3. **Move the `plans/` documents.** `git mv` each match into `archive/{slug}/`. Never move `error-messages.md`.

   ```bash
   find plans/ -maxdepth 1 -type f -name "*$slug*" ! -name "error-messages.md"
   ```

4. **Check the citations.** The script holds the resolution rules.

   ```bash
   bash .claude/skills/pipeline-shared/scripts/check-citations.sh \
     "archive/$slug" "$slug"
   ```

   Exit 0: go to step 5. Exit 1: closeout stops before any commit. Each reported name takes one of two exits:

   | The document | Do this |
   |---|---|
   | exists, and belongs with the feature | put it in `{run-dir}` and run step 2 again |
   | is gone, or was never written | mark every citation of it |

   Put the marker on the citation's line. Use `[not archived]` when the document existed and the pipeline lost it. Use `[no such file]` when the citation names a document to say it is absent. Name the issue that records the loss once per file, in a block below the title. Re-run the script until it exits 0.

5. **Write `archive/{slug}/README.md`.** Give a one-line feature description, the merged PR numbers, and the facts a later reader needs that the decisions file does not hold. Do not edit `CLAUDE.md`; it points at `archive/` and lists no features.

6. **Commit**:

   ```bash
   git add archive/
   git commit -m "chore(plans): archive {slug} planning docs"
   ```

7. **Report** the files archived and any citation marked in step 4.

## What the check cannot tell

A citation and a mention of an artifact type look the same: an inline-code span ending `.md`. A document about the pipeline names `implementation.md` and `status.md` as types, so it stays in `plans/`, unscanned. A feature's own spec, comprehension notes and decisions log cite their sources, so they go in `archive/{slug}/`. Measured in `plans/spec-pipeline-archive-artifacts.md` §Known limit.

Done when `check-citations.sh` exits 0 on `archive/{slug}/`, and every document the feature produced is in `archive/{slug}/` or is a gate log.
