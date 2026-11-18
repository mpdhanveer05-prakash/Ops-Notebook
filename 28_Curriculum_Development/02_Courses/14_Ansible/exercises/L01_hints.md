# L01 Knowledge Check — Hints

1. Think about what happens to a server over time when changes are made manually without being recorded anywhere. What word describes the gap between intended and actual state?

2. Think about running a task twice. If the second run makes no change because the first run already achieved the goal, what property does the task have?

3. Ansible connects to managed nodes to run modules. What protocol does it use for Linux servers? What protocol does it use for Windows servers?

4. Both modules and plugins extend Ansible. The key difference is *where* they run. Modules run on the _____ node. Plugins extend Ansible on the _____ node.

5. Ansible transfers Python code to the managed node and executes it there. What runtime must be installed on the managed node for this to work?

6. Think about which side initiates the connection. In one model the central controller goes *out* to the servers. In the other model the servers' agents go *in* to the central server.

7. What does `useradd` do if the user already exists? Does it check first or does it just try?

8. Ansible has two flags that together give you a preview. One flag prevents any changes from being made. The other flag shows the before-and-after content of files. What are they?
