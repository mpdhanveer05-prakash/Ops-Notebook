# L20 Knowledge Check — Hints

1. The key word is "same result regardless of how many times." An operation is idempotent if running it twice gives the same outcome as running it once. What does this mean for scripts that create resources?

2. The cmdlet starts with Get-Windows. It returns an object with an Installed property. Wrap it in an if statement.

3. This is a standard PowerShell parameter present on any cmdlet that makes changes. It tells the cmdlet to show what it would do instead of doing it.

4. The cmdlet starts with Register-Scheduled. It takes a task name and three separate objects: an action, a trigger, and a principal.

5. The difference is in how you describe what you want. Imperative says "do these steps." Declarative says "this is how things should look." DSC also adds the ability to continuously check whether the state has drifted.

6. The cmdlet starts with Start-Transcript. It captures the entire PowerShell session to a file until you call the matching Stop cmdlet.

7. In a DSC configuration, this keyword specifies which computer the following resource blocks target. It has the same meaning as a "node" in a cluster or network.

8. The cmdlet starts with Start-Dsc. The path points to the directory containing the MOF file. The -Wait flag makes it synchronous.
