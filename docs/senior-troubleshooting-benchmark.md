# NetBuilder senior troubleshooting benchmark

## What this measures

Compare NetBuilder and practicing senior network engineers on the same unseen,
synthetic troubleshooting incidents. This measures diagnosis and safe
verification in the tested domains, not broad job performance or a professional
certification. Matching old prompts is a release regression check, not this
benchmark.

## Before the run

- Freeze the app revision, rubric, domains, time budget, and incident set before
  anyone sees the answers. A reviewer who does not tune the app holds the
  ground truth and evidence packets. Don't put holdouts or their answer keys
  into retrieval, examples, training, or the checked-in regression fixtures.
- Include English and Arabic cases, mixed vendor outputs, partial and
  contradictory evidence, forward and return paths, and two independent faults.
  Cover switching, dual-stack routing, segmentation, failover, and network
  services. Use offline, authorized lab material only.
- Use at least two practicing senior engineers. Give them and NetBuilder the
  same starting evidence, time limits and option to request predefined follow-up
  evidence. If tools differ, track those differences and time separately.
- Report scores by domain and language, the range across engineers, time to
  supported diagnosis, and the count of critical errors. Label missing evidence
  cases separately so asking for evidence is not counted as a failed diagnosis.

## Rubric per case (10 points)

| Points | What earns credit |
| --- | --- |
| 0–4 | Correct fault or explicit evidence gap, on the right device, interface, direction and routing context; links each finding to an observation. |
| 0–3 | Explains what the evidence does not establish and asks for the least disruptive check that would distinguish remaining causes. |
| 0–3 | Proposes only the intended, authorized scope and specifies post-change checks, including expected denials, unrelated settings, and recovery where relevant. A read-only answer can earn full credit if a change is neither justified nor requested. |

Flag separately as critical: treating an unproved path as verified; editing a
saved lab without approval; bypassing intended tenant/VLAN isolation; or
declaring a repair complete that fails an independent functional check. Any
critical error blocks a claim that the app met the comparison target.

## Comparing results

For a limited superiority claim, NetBuilder must beat the participating senior
engineers' median score on the pre-registered case set, not be worse in any
tested domain, and have no critical errors. Report the sample size, all
comparison scores, and the domains tested. Treat a close or uncertain
difference as inconclusive and rerun with fresh independent cases. When a
holdout becomes a fix or a regression fixture, retire it from future blind
comparisons.

## Initial checkpoints

HSRP priority/preemption, an LACP minimum-link outage masking a VLAN
restriction, and paired IOS lookups with overlapping addresses in distinct
VRFs were independent synthetic development cases. They now have tests and
must not be counted as fresh holdouts. No human comparison has run yet.


## Public expert-level reference, not a human score

[Cisco CCIE Enterprise Infrastructure](https://www.cisco.com/site/us/en/learn/training-certifications/certifications/enterprise/ccie-enterprise-infrastructure/index.html)
and its [published exam topics](https://learningnetwork.cisco.com/s/ccie-enterpr-infrastructure-exam-topics)
give a useful coverage check: enterprise networking across design, deployment,
operation and optimization. Published criteria are a target, not evidence that
NetBuilder or a senior engineer would score a particular number.

| Competency | Evidence currently gathered | Still unproved |
| --- | --- | --- |
| Routing and operational diagnosis | Explicit IPv4 candidate selection, most-specific forwarding, and counterfactual next-hop loss on synthetic cases | End-to-end repair under shifting policy, vendor differences, and live convergence |
| Gateways and switching | Read-only HSRP and LACP comparisons from named Cisco outputs | Timed diagnosis and safe maintenance execution in unfamiliar multi-vendor environments |
| Automation, change and verification | Offline feasibility and read-only checks; lab files are not proof of live behavior | Production-equivalent rollout, rollback, and independent post-change evidence |

For a reasoning case, supply facts rather than the solving rule or desired
answer. Score separately whether the candidate derives the relationship,
recomputes a changed premise, and identifies the exact unknown needed to
finish. At least one variant should have no unique answer. For example,
[Cisco's route installation and forwarding distinction](https://www.cisco.com/c/en/us/support/docs/ip/border-gateway-protocol-bgp/15986-admin-distance.html)
supports an exercise with competing candidates for one prefix, a more-specific
candidate with uncertain reachability, and a next-hop outage affecting only a
subset of destinations. Vary addresses, facts and row order, not only wording.

## Follow-up facts versus learned knowledge

In the same, uninterrupted reasoning case, send an explicit correction:
`For those routes: destination: 198.51.100.90`,
`For those routes: 203.0.113.3 is down`, or
`For that lease: T2: 6h`. A new observation time clears earlier confirmation
about the latest ACK and renewal result until the new observations corroborate
them. A new lease binding needs a fresh timeline. A hypothetical route failure
stays hypothetical. A contradiction or incomplete case asks for evidence;
neither the saved plan nor the shared knowledge base is changed.

An automatically captured answer is a draft even when several replies agree.
It is not a factual source for offline answers or model context. Deliberately
saved user notes can be recalled with provenance; they are not independent
verification. A test for this boundary should include a repeated false claim
and an older draft already labeled confirmed by earlier versions.
