---
lesson: C18-L17
type: answers
---

# L17 Answers — Azure Functions for event-driven notifications

**Q1.** What is the Flex Consumption plan and how does it differ from the Consumption plan?

Flex Consumption is a newer plan that adds VNet integration and always-ready instances to the serverless model. The original Consumption plan has no VNet integration, cold-start latency on first invocation, and no reserved minimum instances. Flex Consumption allows Brewbase Functions to reach private endpoints (PostgreSQL, Redis) while still scaling to zero when idle.

**Q2.** A Brewbase Function uses an identity-based Service Bus trigger. What connection string setting is replaced, and what two settings are used instead?

The `AzureWebJobsServiceBus` connection string (which contains the SAS connection string) is replaced. Instead, the app setting `ServiceBusTrigger__fullyQualifiedNamespace` provides the namespace hostname and `ServiceBusTrigger__credential` is set to `managedidentity`. The function runtime uses the app's managed identity to obtain a token from Entra ID.

**Q3.** What is a poison queue and when does Azure Functions create one?

A poison queue is a dead-letter queue where messages are moved after a configurable number of failed delivery attempts. For Service Bus triggers, the Service Bus dead-letter queue serves this purpose. For Storage Queue triggers, Functions creates a separate queue named `<original-queue>-poison`. Brewbase monitors the poison queue with an alert to detect processing failures.

**Q4.** Why is idempotency required for the Brewbase notification function?

The Service Bus trigger uses at-least-once delivery. If the function crashes after sending a notification but before completing the message lock, the message is redelivered and the notification function runs again. Without idempotency, the customer receives a duplicate notification. The function uses a Redis key `notif:{orderId}` to record sent notifications and skips duplicate sends.
