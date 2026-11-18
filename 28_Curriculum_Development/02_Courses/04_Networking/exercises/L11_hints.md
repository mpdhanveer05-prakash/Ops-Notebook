# C04-L11 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: getting oriented in the capture</summary>

Write down which address is the client and which is the server, and note that the capture was taken **at the server**. Anything lost between the till and the server will therefore never appear in it: you can only see the *gap* it leaves. Frames 1-3 are the part you already know from section 4.5.
</details>

<details><summary>Hint 2: following the sequence numbers</summary>

For each client data segment, write the byte range it covers. Each one should start where the previous one ended. Find the first segment whose start does not equal the previous end: the bytes in between never arrived here.
</details>

<details><summary>Hint 3: the server's acknowledgements</summary>

A normal ACK moves forward. An ACK that repeats the same number while new data keeps arriving is a duplicate ACK. Count them and look at their SACK blocks: they list what the server holds *beyond* the gap. What does the sender do after the third duplicate?
</details>

<details><summary>Hint 4: the window values</summary>

The window is multiplied by 2 to the power of the scale announced in the SYN (frame 1 for the client's own window). From frame 16 onwards, read the server's `win` field carefully. What does that value tell the client to do, and what are frames 17 and 19 for? Look at the time gaps between them too.
</details>

<details><summary>Hint 5: the reset and the diagnosis</summary>

Check the direction of frame 21. The server sent it about five seconds after it stopped accepting data. Ask yourself which part of the server could decide to give up on a connection whose data it had not read. Then separate the two problems: one lasted 3 milliseconds and fixed itself; the other lasted five seconds and ended the connection.
</details>

<details><summary>Hint 6: choosing transports</summary>

For each feature ask: must every message arrive, in order? Is a late message still useful? Does the device change networks while connected? Name the property that decides it, not only the protocol.
</details>
