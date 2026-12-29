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

