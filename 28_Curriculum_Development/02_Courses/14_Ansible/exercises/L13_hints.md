# L13 Knowledge Check — Hints

1. Think about what happens when two engineers have different ansible-core versions installed. The same playbook may succeed for one and fail for the other. What technology bundles all dependencies into one consistent artifact?

2. `ansible-builder` reads a YAML file and produces a container image. What command do you run to build it?

3. The file that defines an execution environment is similar to a Dockerfile or a requirements.txt but specific to Ansible. What is its name?

4. `ansible-navigator` can record a run to a JSON file. What command reads that file back and replays the run interactively?

5. AWX was the open-source project behind Ansible Automation Platform. What event happened to its releases in mid-2024?

6. When you run `ansible-playbook` from the CLI, you get one-time output. What three capabilities does an automation controller add that the CLI lacks?

7. `ansible-navigator` can run in `stdout` mode (like ansible-playbook) or in `interactive` mode (a TUI). What is a TUI?

8. Event-Driven Ansible uses rulebooks. A rulebook has three parts. What are they?
