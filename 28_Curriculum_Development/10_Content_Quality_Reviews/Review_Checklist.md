# Content Review Checklist

> Use for every syllabus, lesson, lab, project and assessment before changing its status. Record results in `Review_Log.md` (one row per review).
> Status meanings and rules: `00_Research_Analysis/Curriculum_Design_Principles.md` §10. **Never mark `validated` without executing every command.**

## A. Syllabus review (draft → reviewed)

- [ ] Every topic and practical item in `Course_Requirements_From_Brief.md` for this course is covered, or moved to the owning course with an `owner_links` refresher.
- [ ] No topic owned by another course is taught in depth here.
- [ ] Lessons are meaningful units (60-180 minutes typical); no padding, no mega-lessons.
- [ ] Objectives are measurable; each module reaches the course exit level.
- [ ] Prerequisites point backwards or to other courses; the order is teachable.
- [ ] Labs are local-first; cloud labs have cost and cleanup; one broken-environment lab per module from module 2 on.
- [ ] Deprecated/renamed technologies are flagged with DEP IDs and current alternatives are used.
- [ ] Hours are honest.
- [ ] Skill validations test real competency (environment-based, scripted or rubric pass criteria).
- [ ] `build_curriculum.py --check` passes.

## B. Lesson review (draft → reviewed)

- [ ] All 14 template sections present, in order.
- [ ] Terms defined before use; key terms table present.
- [ ] Technical accuracy cross-checked against at least two authoritative sources (list them in the review log).
- [ ] Commands are correct for the stated OS and versions; config files are complete.
- [ ] Expected outputs shown; troubleshooting steps are specific (symptom → cause → fix).
- [ ] Diagram(s) accurate, labelled, with flow caption and alt text.
- [ ] Knowledge check aligned with objectives; answers explained.
- [ ] Assignment has testable acceptance criteria; hints and solution are separate.
- [ ] Originality: no copied or closely paraphrased text, code or diagrams; any quotation < 15 words and attributed.
- [ ] No implied vendor endorsement; licences respected.
- [ ] Costs and free-tier limits stated; cleanup verified.

## C. Technical validation (reviewed → validated)

- [ ] Every command and lab step executed on the stated environment.
- [ ] Record: date, host OS, tool versions, any deviations.
- [ ] Validation scripts pass; cleanup leaves nothing running or billing.
- [ ] Broken-environment setup scripts reproduce the intended fault.

## D. Publication (validated → ready)

- [ ] Editorial pass: plain English, consistent terminology, no broken links (`verify_urls.py` for further reading).
- [ ] Alt text and accessibility checks done.
- [ ] Status and `last_reviewed` updated in the file front matter and the progress tracker.
