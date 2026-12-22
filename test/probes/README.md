# Diagnostic probes

These are print-only harnesses, not tests: each one runs a list of real
phrasings through the planner or the offline reply path and prints what came
out - the plan, the route, the intent, the first lines of the answer. They
exist to find gaps. They assert nothing, so they are kept out of the default
`flutter test` run on purpose (their file names do not end in `_test.dart`);
a probe that always passes says nothing and pads the suite count.

Run one on demand:

```powershell
powershell -ExecutionPolicy Bypass -File tool/with_flutter_lock.ps1 flutter test test/probes/zz_tmp_parse_probe.dart
```

| File | Prints |
| --- | --- |
| `zz_tmp_parse_probe.dart` | plans, follow-ups, replies and canonical forms for briefs said casually |
| `understanding_answer_gaps_probe.dart` | playbooks, flow, scenario, scope and reply for fault reports |

When a probe shows a wrong answer, the fix is not in here: add a case with a
real `expect` to the matching regression file (`test/understanding_gaps_regression_test.dart`
for plans and follow-ups, `test/answer_routing_gaps_test.dart` for replies),
then fix the reader. A probe input that has such a case can be deleted from
the probe.
