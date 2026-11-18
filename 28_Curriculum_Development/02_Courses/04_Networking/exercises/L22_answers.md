# L22 Knowledge Check — Answers

## Question 1
**Correct answer: C**
The correct command uses `sudo` (required for raw socket access), `-i eth0` (interface), `-nn` (no name resolution), `-w capture.pcap` (write to file), and `tcp port 3000` (BPF filter). Option B uses Wireshark display filter syntax in a tcpdump command — invalid. Option D uses tshark with display filter syntax as a capture filter — also invalid.

## Question 2
**Correct answer: C**
TCP retransmissions occur when segments are not acknowledged. The sender retransmits after the retransmission timeout (RTO) expires. With packet loss, every retransmission doubles the RTO: first retransmission at ~200ms, second at ~400ms, third at ~800ms. Fifty retransmissions in 10 seconds indicates significant ongoing packet loss on the path.

## Question 3
**Correct answer: C**
BPF filters run in the kernel — they tell the kernel to drop packets before copying them to the capture buffer. This reduces CPU and disk usage. Display filters run after capture on the full set of captured packets; they never reduce what is stored. The two use completely different syntax (BPF uses `port 80`; Wireshark uses `tcp.port == 80`).

## Question 4
**Correct answer: D**
When a TCP client sends SYN and receives RST immediately, either nothing is listening on the destination port, or a stateful firewall is sending RST on behalf of the blocked connection. The RST is not a retry mechanism or a graceful close (which uses FIN).

## Question 5
**Correct answer: C**
The TCP receive window is advertised in every segment. When the receiver's buffer fills up (slow application), the window shrinks to 0 and the sender must pause. The sender sends periodic window probe segments to check if the window has opened. This is called a zero-window condition and causes the application to stall.

## Question 6
**Correct answer: D**
TLS is terminated at the load balancer, so traffic between the load balancer and application servers is plaintext HTTP. To capture readable HTTP, you must capture on the load balancer's internal (LAN) interface — where traffic has already been decrypted — or on the application server itself, which receives plaintext requests from the load balancer.

## Question 7
**Correct answer: D**
`dns.flags.rcode != 0` matches DNS responses with a non-zero return code. RCODE 0 means success. Non-zero means: 1=FORMERR, 2=SERVFAIL, 3=NXDOMAIN, 5=REFUSED. These are error responses indicating something went wrong with name resolution.

## Question 8
**Correct answer: C**
Packet captures on user-facing interfaces contain personal data: usernames, session tokens, search terms, passwords (over HTTP), payment details and medical queries. GDPR and similar regulations require a lawful basis for processing personal data. Captures should be retained only as long as needed, stored securely and deleted after analysis. Answer A is wrong — captures are always a data privacy concern regardless of server ownership.
