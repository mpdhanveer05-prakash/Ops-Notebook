# C01-L16 Practical assignment: reference solution

Open only after you have a complete plan of your own. This is one good answer, not the only one; the marking notes at the end say what matters.

## 1. User stories

**Customer story**

> As a **customer with a food allergy**, I want **to see which allergens each menu item contains before I order**, so that **I can avoid drinks and food that could make me ill**.

1. **Given** the Oat Latte has allergens "oats (gluten)" recorded, **when** I open the menu, **then** the item shows the label "Contains: gluten (oats)" next to its price.
2. **Given** an item whose allergen information has not been completed by a manager, **when** I open the menu, **then** the item shows "Allergen information not available - please ask staff", and never shows an empty allergen list.
3. **Given** an item recorded as containing no listed allergens, **when** I open the menu, **then** it shows "No listed allergens", which is visibly different from criterion 2.
4. **(Non-functional) Given** the full menu of all items, **when** I open the menu page on a phone with text size set to 200%, **then** every allergen label is fully readable without horizontal scrolling and is read aloud correctly by the phone's screen reader.

**Shop manager story**

> As a **shop manager**, I want **to record and update the allergens for each menu item**, so that **customers get accurate safety information**.

1. **Given** I am signed in to the admin page, **when** I tick "milk" and "nuts" for the Hazelnut Mocha and save, **then** the customer menu shows "Contains: milk, nuts" for that item within 5 minutes.
2. **Given** I try to save a new menu item without completing the allergen section (neither any allergen ticked nor "none of the listed allergens" ticked), **when** I press Save, **then** the item is not published to the customer menu and I see the message "Allergen information is required".
3. **(Non-functional) Given** any change to an item's allergens, **when** it is saved, **then** an audit record shows who changed it, when, and the old and new values.

## 2. Stage table

| Stage | What happens for allergens | Who is involved | Output |
|---|---|---|---|
| **1. Plan** | Product owner gathers the need from shop managers and a food-safety adviser, writes both stories and criteria, agrees the list of allergens to track, and ranks the stories at the top of the backlog | Product owner, shop managers, food-safety adviser | Two stories with criteria, agreed allergen list |
| **2. Design** | Developers decide: an `allergens` table linked to menu items plus an `allergens_complete` flag; `GET /menu` returns allergens per item; admin page has tick boxes and a "none of these" option; every change writes an audit record. Operations engineer adds a metric "menu items with incomplete allergen data" and an alert if any published item has incomplete data. Designer sketches the labels | Back-end and front-end developers, designer, operations/DevOps engineer | Design note, API field and database change agreed |
| **3. Build** | Developers write the database migration, API change, admin form, customer labels and automated tests; every change reviewed in a pull request | Developers, reviewers | Merged changes in version control |
| **4. Test** | CI runs unit and integration tests on each change; tester runs end-to-end tests in the test environment; shop managers do UAT in staging | CI system, tester, shop managers | Passing tests, UAT sign-off |
| **5. Release** | Team tags new versions of `orders-api` and `web`, writes release notes (including a note for shop staff), raises a normal change with rollback plan; feature flag off | Product owner, change approver, operations | Approved change, release notes |
| **6. Deploy** | Pipeline promotes the same versions to staging then production; managers enter allergens for all items while the customer display is still off; operations turns the flag on for one pilot shop when the metric shows 0 incomplete items | Operations/DevOps engineer, pipeline, shop managers | Feature live in one shop |
| **7. Operate** | Support desk answers manager questions about the admin page; shop staff told what customers will see | Support desk, operations, shop staff | Answered tickets, short how-to note |
| **8. Monitor** | Dashboards show menu page load time and the "incomplete allergen data" metric; alert fires if any published item becomes incomplete | Operations, developers | Metrics, alerts |
| **9. Feedback** | Pilot shop and customers report results (for example, requests to show "may contain traces"); new stories go into the backlog; flag turned on for all shops | Shop staff, customers, product owner, team | New backlog items, full rollout |

## 3. Test plan

| Level | Specific test | Proves criterion |
|---|---|---|
| **Unit** | `allergen_label(["milk", "nuts"], complete=True)` returns "Contains: milk, nuts"; `allergen_label([], complete=False)` returns "Allergen information not available - please ask staff"; `allergen_label([], complete=True)` returns "No listed allergens" | Customer 1, 2 and 3 |
| **Integration** | With a test database containing one item with milk and one incomplete item, `GET /menu` returns the right allergen list and `allergens_complete` value for each in its JSON | Customer 1 and 2 |
| **Integration** | Saving an allergen change through the API writes an audit row with user, time, old and new values | Manager 3 |
| **End-to-end** | A browser-automation script signs in to the admin page, ticks "milk" and "nuts" for Hazelnut Mocha, saves, opens the customer menu and checks the label appears within 5 minutes; a second script tries to save an item with no allergen choice and checks the error message and that the item is not on the menu | Manager 1 and 2 |
| **End-to-end (accessibility)** | Automated accessibility check of the menu page at 200% text size, plus a manual screen-reader pass | Customer 4 |
| **UAT** | Two shop managers enter allergens for their real menu in staging, compare every item against the suppliers' product sheets, and sign off that the customer menu matches | Manager 1, Customer 1-3 |

## 4. Environment and release plan

- **Environments:** developer's machine (dev) → shared test environment (automated and end-to-end tests) → staging (UAT and rehearsing the deployment and the migration) → production, first with the flag off, then for one pilot shop, then all shops.
- **Realistic drift:** staging holds 15 tidy test menu items entered by developers, while production holds about 120 items, including seasonal and discontinued ones, entered by many managers with special characters in names. Some production items might have no allergen data at all on day one, which would show the "not available" message for most of the menu if the flag were turned on too early. Mitigation: load staging with a masked copy of the production menu, and turn the display on only when the "incomplete" metric is zero.
- **Change type: normal.** It is a new feature touching the database, the API and the web front end, so it is not a routine pre-approved (standard) change; nothing is broken right now, so it is not an emergency. It needs review and approval with a rollback plan.
- **Rollback plan:**
  - *First step:* turn the feature flag off. Customers stop seeing allergen labels immediately; managers' entered data stays in the database. Check: the menu page no longer shows labels and its load time and error rate return to their previous values on the dashboard.
  - *If the new versions themselves misbehave:* redeploy the previous versions of `orders-api` and `web` through the pipeline. The migration only **added** a table and a column, so the old versions keep working with the new schema and no data is lost. Check: the version numbers reported by the services match the previous release and the end-to-end smoke test (place an order, view the menu) passes.
  - *Communication:* tell shop staff that allergen labels are temporarily unavailable and to answer allergen questions from the paper allergen sheet.

## 5. Delivery-model choice

**Scrum, with extra safety checks.** The requirements are mostly known but will be refined by managers and customers (for example, wording and "may contain traces"), and the feature splits naturally into slices that can each be finished in a sprint: allergen entry and audit first, customer display second. Short iterations let shop managers try the admin page early and correct misunderstandings before customers see anything. Because wrong allergen data is a safety issue, the team adds safeguards inside the sprint process: the food-safety adviser approves the allergen list, UAT against supplier sheets is part of the definition of done, and the customer display stays behind a flag until the data is complete. A full waterfall approach is not needed because there is no fixed external specification or regulator demanding phase sign-off, and Kanban would also be acceptable for a team that already works that way.

## Marking notes

- **Stories and criteria:** each criterion must be checkable with yes/no by someone else ("quickly", "clearly" or "user-friendly" without a number or condition fail). At least one criterion must cover missing or wrong data, and the best answers make "unknown" visibly different from "none". At least one must be non-functional (speed, accessibility, audit, security).
- **Stage table:** all nine stages, in order, each with at least one role. Award credit for design and monitor rows that are specific to allergens (a metric for incomplete data is a strong answer).
- **Test plan:** a test that only says "unit test the feature" does not count; there must be a concrete input and expected result, linked to a criterion.
- **Rollback:** must state what is restored (flag off, previous versions) and how success is confirmed. A plan that would delete managers' entered data without saying so should be questioned in feedback.
- **Delivery model:** Scrum, Kanban or a plan-driven approach can all pass if the justification names a property of this feature (safety, size, how settled the requirements are) and says how the safety risk is managed. "Agile is best" with no reason does not pass.
