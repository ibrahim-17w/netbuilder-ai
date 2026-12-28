# OSPF link loss and restoration (offline exercise)

Three model routers in area 0. Bidirectional links R1-R2 and R2-R3 each cost 10; direct R1-R3 costs 50. R3 originates a loopback. No redistribution, ECMP, or other routing protocol. Predict the converged next hop from R1 to R3's loopback; the uniform loopback cost does not affect the choice.

| Step | Event | Expected next hop | Transit cost |
| --- | --- | --- | --- |
| 1 | All interfaces up | R2 | 20 |
| 2 | R1-R2 goes down | R3 | 50 |
| 3 | With R1-R2 still down, R1-R3 goes down | No route | None |
| 4 | R1-R3 comes back | R3 | 50 |
| 5 | R1-R2 comes back | R2 | 20 |

Challenge: explain why no route is the correct answer at step 3 even though R2-R3 is running. The worksheet describes steady-state shortest paths only, not converging behavior, OSPF packet exchanges, timing or native results. In a disposable simulator lab use explicit interface costs; verify adjacency (show ip ospf neighbor) and the loopback route (show ip route) at each stage before judging. Do not assume brief ping losses prove an incorrect final route.
