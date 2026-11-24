---
lesson: C18-L17
type: hints
---

# L17 Hints — Azure Functions for event-driven notifications

**Q1 hint:** What networking feature does Flex Consumption add that the original Consumption plan lacks? What is the minimum number of instances Flex Consumption can be configured to keep warm?

**Q2 hint:** The identity-based connection uses two settings: one for the namespace hostname and one to tell the runtime to use managed identity. What is the naming convention for these settings in Functions v4?

**Q3 hint:** What happens to a message that fails `maxDeliveryCount` times on a Service Bus queue? For a Storage Queue trigger, what is the name of the queue that Functions creates for failed messages?

**Q4 hint:** What Redis operation can record that a notification was already sent for a given `orderId`? How does the function check for duplicates before sending?
