# L02 Knowledge Check — Hints

1. One package is the engine only. The other bundles the engine with many additional collections. Which is smaller and more predictable for production use?

2. Think about what happens when two Python tools need different versions of the same library. What problem does isolation solve?

3. There are four places Ansible looks for its config file. The environment variable has the highest priority. The system-wide file has the lowest. What are the two in between, in order?

4. You want to know which `ansible.cfg` file Ansible is reading right now. What one command shows the config file path along with the Ansible version?

5. You have variables that apply to all hosts in the `web` group. Where do you put them so Ansible picks them up automatically without editing the inventory file?

6. Run `ansible-inventory --graph` on your inventory. What does the output look like? What does the `@` symbol prefix mean?

7. The variable that tells Ansible which SSH private key to use starts with `ansible_ssh_`. What is the full variable name?

8. You want to check that Ansible can connect to every host. The `ping` module is in the `ansible.builtin` collection. How do you run it against all hosts?
