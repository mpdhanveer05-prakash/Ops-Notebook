# C02-L03 Knowledge check: answers

1. **c) Bash.** Windows Terminal is a terminal emulator (it displays text), `/dev/pts/0` is the pseudo-terminal device an SSH session is attached to, and `ls` is a command the shell runs.

2. **b) 5.** Section 5 documents file formats and configuration files: `man 5 sshd_config`. Section 8 has the *program* `sshd` (`man 8 sshd`); section 1 has user commands such as `ssh`; section 7 has overviews.

3. `learner` is the user, `rocky1` the host, `log` the **last component** of the current directory (the Red Hat-family prompt shows only that, unlike Ubuntu's full path), and `$` means an ordinary user, not root. The square brackets are simply Rocky's prompt style. You are probably in `/var/log`, but it could be any directory called `log`; `pwd` tells you for certain.

4. Command `tail`; options `-n 20` (a short option with the value 20: show the last 20 lines) and `--follow` (a long option: keep the file open and print new lines as they are written); argument `/var/log/syslog`. It prints the last 20 lines of Ubuntu's system log and then keeps printing new lines until you press Ctrl+C.

5. The current directory is a property of each process. An external `cd` program would run as a child process (C01-L08), change *its own* directory and exit, leaving the shell where it was. Only code running inside the shell process can change the shell's directory, so `cd` is built into Bash.

6. `which` only searches the directories in PATH for an executable file, and there is no `cd` file because `cd` is a builtin (answer 5). `type cd` ("cd is a shell builtin") or `command -v cd` ("cd") report it correctly; `help cd` documents it.

7. The file contains bytes that the terminal interprets as control sequences, for example one that switches to the line-drawing character set. The shell and the server are fine. Type `reset` and press Enter, even though the letters look wrong (`stty sane` is a lighter alternative). Next time look inside unknown files with `less` or `cat -v`.

8. Ctrl+Z **suspends** the foreground program (signal SIGTSTP); it is paused, not ended, so it still holds its open files. (If the disk is still filling, something else, perhaps a child process the script started, is still writing; the paused script itself does not run.) To really stop it: `jobs` to see it, then `fg` and Ctrl+C, or `kill %1`. Then check with `ps` that no child processes remain.

9. Press **Ctrl+R** and type part of it (for example `find`), pressing Ctrl+R again to step back to older matches; or `history | grep find` and run it with `!number`. Ubuntu keeps 2,000 commands in `~/.bash_history`.

10. Any two: what you see on a web page may not be what is copied (hidden text, clipboard replacement); typographic quotes and dashes change the command's meaning or break it; on some terminals a pasted line containing a newline runs immediately; a root shell gives any mistake or malicious command full control of the server; you have not read and understood every part (section 4.4).
