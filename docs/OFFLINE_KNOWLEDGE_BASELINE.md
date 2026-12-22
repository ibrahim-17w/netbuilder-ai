# Offline content baseline

The **legacy ranked answer record** denominator is 545: 221 catalog topics, 172 diagnostic playbooks and 152 small factual answers. These are the three static collections ranked by `KnowledgeIndex`; their identifiers are unique within each family. See `python tool/audit_offline_knowledge.py` (read-only; standard library).

Five literal IDs are reused across families, leaving 540 distinct literal IDs. A broad topic and a diagnostic case can legitimately share a subject, while two differently named records can overlap in meaning. Neither the primary record count nor an ID/title deduplication measures total unique semantic knowledge. Measure separately whether the app answers distinct realistic questions in a fixed, reviewed benchmark.

The unified mirror adds five representative offline knowledge documents plus six curated Advisor summaries, for 556 raw static index records. The mirror summaries, 60 concept registry specifications, legacy fallback branches, topic coverage questions, alternate phrasings, rendered aspects, translations, user-memory notes and generated combinations are not added to the ranked-record denominator. New bilingual Study rows are reported separately and each question counts once.

To honestly claim 3× this ranked record baseline with the same accounting requires at least 1,635 searchable curated records, or at least 1,090 additional records. This does not mean 3× every networking concept or 3× the quality of every answer.
