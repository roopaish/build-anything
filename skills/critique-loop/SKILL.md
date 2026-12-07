---
name: critique-loop
description: Score any piece of work out of 10 with evidence and keep fixing until it is 10/10 - rubrics for UI, security, API, data, accessibility, performance, tests and copy, a round-by-round log, and an independent reviewer subagent that sees only the evidence (screenshots, the threat model, the API surface) and never the author's notes. Use after building anything, when asked to review or polish, and before calling a project done.
---

# Critique loop: until 10/10

The goal is 10/10 in every area that applies: UI, security, API, data, accessibility, performance, tests, copy. A score without evidence doesn't count, and the author doesn't get the last word: an independent reviewer does.

## Scale (same for every area)

| Score | Means |
| --- | --- |
| 5 | Works, but a reviewer would flag obvious problems on first look. |
| 7 | Decent. A careful reviewer lists several real issues. |
| 9 | Only nits left, each written down. |
| 10 | Nothing left that a strict reviewer would flag. Remaining nits are fixed, or accepted with a written reason a reviewer agrees with. Verified with evidence, in both themes / under load / under attack as the area requires. |

Half points are fine. Score each **section** (a screen, an endpoint group, a threat area), not just the whole.

## Rubrics

**UI** (per section): hierarchy · clarity · touch and accessibility · consistency with the system · modern craft · dark mode · states (loading, empty, error) · truth (every claim on screen is backed by the product). Evidence: before/after screenshots, phone and desktop, light and dark (`ui-build-iterate`).

**Security**: the `security` checklist; score = how much of what applies is built **and** tested **and** in `SECURITY.md`, minus open findings. Any open way to read another user's data, spend money twice, or ship insecure config caps the score at 5. Evidence: tests named per item, a reviewer's attack attempts.

**API**: consistent paths and errors · every route has auth declared and is in the access test · bounds on all input · owner-scoped lookups · transactions and locks where state changes · OpenAPI complete and the generated client in sync · useful messages. Evidence: the OpenAPI file, access test output.

**Data**: schema constraints and indexes match queries · migrations reviewed · ledger for money · lock order documented · seeds safe · backups restore. Evidence: schema, migration SQL, restore-drill output.

**Accessibility**: axe clean on every screen · names match visible text · keyboard and screen reader paths work · contrast AA both themes · large text doesn't break layouts. Evidence: axe run in e2e.

**Performance**: LCP < 2.5 s and CLS < 0.1 on a throttled phone for public pages · lists virtualised past ~100 rows · no request waterfalls on first load · API p95 under load (`e2e/load.ts`) · bundle size noted. Evidence: measurements, not impressions.

**Tests**: every flow has web e2e, every web test has a phone flow or a reason, every rule and race has an API test, retries 0, CI green. Evidence: counts and the coverage script.

**Copy**: plain, sentence case, consistent units and terms, human error messages, nothing claimed that isn't true.

## The loop

1. **Baseline.** Score every section with evidence, before touching anything. Write it in `docs/critique/<area>.md`: section, score, specific problems ("'1 results'", "the bell floats with no container"), not adjectives.
2. **Fix**, shared things first (a primitive, a middleware, a helper) so one fix lifts many sections.
3. **Re-score** with fresh evidence. Write "After: N/10" and what changed, with images or test names.
4. **Raise the bar** when a section reaches 9: what would make it 10? List and fix.
5. **Independent review** (below). Every finding goes back into step 2.
6. **Stop** only when every section is 10 by your own score and the independent reviewer's latest round finds nothing that keeps any section below 9.5, with every remaining nit fixed or accepted in writing. If eight rounds pass without converging, stop and report what's left and why.

Commit per round ("Third-review fixes: ...") so the history shows the climb.

## Independent reviewer

A fresh subagent that **never sees the code or your critique notes**, only evidence:

- UI: the latest screenshots (both themes, phone and desktop) and one paragraph on who the product is for. Prompt: "Score each section 0–10 on hierarchy, clarity, touch/accessibility, consistency, craft and dark mode. Be strict: 9–10 means nothing a design reviewer would flag. List every issue, specific and located."
- Security: the API surface (OpenAPI), `SECURITY.md`, and the code, with the instruction to attack (IDOR, role escape, races on money, replay, enumeration, SSRF, uploads, CSP, insecure config) and report only findings with a concrete exploit path.
- API/tests: the OpenAPI file and the test list; ask what's missing or inconsistent.

Use a new reviewer each round (no memory of earlier rounds), so it can't anchor on its last scores. Keep a table:

| Section | Review 1 | 2 | 3 | 4 | Final |
| --- | --- | --- | --- | --- | --- |
| Home | 7.0 | 8.0 | 9.0 | 9.5 | **9.5** |

## Honesty rules

- Scores go up only with new evidence.
- Say what the evidence can't show (no real device, no real gateway, no production traffic).
- A "10" with an accepted nit names the nit and the reason ("'Pay after service' wraps to two lines; 'Pay later' would wrongly suggest credit").
