# Case study analysis

Source: "How we made deployments boring", Harbour Retail Engineering (fictional practice post, included in the dossier folder)

## Context
An eight-person team that has worked together for six years, one service with two dependencies, a quarter free of feature work, and an Operations colleague moved into the team. The post says it was a quiet year without major launches.

## Problem
Checkout shipped once a fortnight; the post gives no measurements of the pain, only the word "painful".

## Practice
Trunk-based development, a single shared pipeline, feature flags, and removing the staging environment. These are practices and one environment change, not a tool choice; the post names no products.

## Evidence
No numbers are given: no deployment counts, no change fail rate, no recovery times, no period. "Customers noticed" is an unmeasured claim. Three teams that tried the same approach are mentioned only to say they are not discussed, which is a survivorship warning.

## Transferability
Conditions behind the result that may not hold elsewhere: a stable, experienced team, a full quarter of protected time, an embedded operations person, few dependencies. A team without those would start with one of them, for example protected time to improve and a measured baseline, before copying the practices. Deleting staging is risky without feature flags and fast rollback, which the post mentions only in passing.
