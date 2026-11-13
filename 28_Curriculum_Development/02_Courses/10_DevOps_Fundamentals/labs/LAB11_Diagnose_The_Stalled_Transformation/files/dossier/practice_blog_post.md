# How we made deployments boring (fictional engineering blog post, for practice)

*Harbour Retail Engineering, written by the platform team. This post is invented for the course; no real company is described.*

Last year our checkout service shipped once a fortnight. This year it ships every day. We did it by adopting trunk-based development, a
single shared pipeline and feature flags, and by deleting the staging environment. Our change fail rate fell from "painful" to "rare"
and our customers noticed. Everyone should do the same.

Our team has eight engineers who have worked together for six years, and we had a quiet year with no major launches. Our service has
two dependencies. The leadership team gave us a full quarter without feature work to rebuild the pipeline, and our colleagues in
Operations moved a person into our team. Three teams that tried the same approach in other parts of the company are not mentioned here
because we were not involved.
