# LAB12 — Same Work, Two Strategies

**Course:** C09 · **Lab ID:** C09-LAB12 · **Automation:** manual  
**Tier:** local · **Cost:** Free · **Time:** 50–65 minutes

## Scenario

A provided script describes three features and one urgent hotfix over a simulated two-week period. Execute this scenario twice — once with trunk-based development (feature flags) and once with Gitflow — then compare the graphs and document which approach worked better for a stated team type.

## Setup

```bash
bash setup.sh   # provides the scenario description in SCENARIO.md
```

## Tasks

**Round 1: Trunk-based / GitHub flow**

1. Create a local repository.
2. Execute each scenario step as a short-lived branch merged to main.
3. Use a feature flag (a config key) to hide the incomplete feature.
4. Record `git log --oneline --graph > round1.txt`.

**Round 2: Gitflow**

1. Create a second local repository.
2. Create `develop` from the first commit on main.
3. Execute each scenario step following Gitflow conventions: feature branches merge to develop; release branch from develop; hotfix from main.
4. Record `git log --oneline --graph > round2.txt`.

**Comparison**

5. Count the number of merge commits and total branches in each round.
6. Measure the simulated time-to-production for the hotfix in each strategy.
7. Write `comparison.md` answering: for a team deploying a web service continuously, which strategy is better and why?

## Success criteria

- Both repositories match the scenario (all features and hotfix present in main).
- `round1.txt` and `round2.txt` exist and are non-empty.
- `comparison.md` exists with a justified recommendation.

## Cleanup

```bash
rm -rf ~/brewbase-tbd ~/brewbase-gitflow
```
