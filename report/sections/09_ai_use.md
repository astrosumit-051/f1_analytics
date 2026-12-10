# Use of AI tools

[Sumit and Aiden: check every statement in this section and fill in each highlighted
part in your own words before submission. Do not claim a check that was not done.]{.mark}

## Which tools we used and for what

We used two AI tools. **Claude** (Anthropic), through Claude Code sessions, wrote
most of the code and drafted most of this report. **OpenAI Codex** carried out the
December 9 validity audit (issue #70) and helped condense an earlier draft of the
report. [Aiden: confirm what you used Codex for, including whether the early R
prototype was written with it, and list any other AI tool either of us used, or write
"none".]{.mark}

Each Claude session worked on one GitHub issue under written rules kept in the
repository: stay inside the issue's folders, never read held-out outcomes outside the
issue that allows it, and record any change to a shared definition in the decision
log. No pull request was merged without a person's explicit approval; some merges were
carried out by a Claude session at Sumit's request.

| Task | What the AI did | How we checked it |
| -------------------- | -------------------------------------- | -------------------------------------- |
| Data and pairs | Claude wrote the coverage script and the pipeline that builds every pair and its inputs. | It rebuilt all 354 battles in the original export; a rebuild from raw data is byte for byte identical; an independent script rechecked 6,768 training values. |
| Model, selection and freeze | Claude wrote the model code, the 2024 selection rule and the freeze. | The rule was committed before 2024 was scored. Automated tests pass, and a fit with the lme4 package matches. |
| Evaluation and extensions | [Aiden: describe what the AI did here.]{.mark} | [Aiden: describe how you checked it.]{.mark} |
| Locked 2025 test and 2026 check | Claude ran each once, after Sumit's written sign-off. | Receipts with file hashes are committed. Neither run was repeated. |
| Port to R | Claude translated every Python step into R. | Every deterministic number matches the Python run, and the R code reads no 2025 or 2026 outcome. |
| Audits | Claude audited the project on November 28 and checked the model on December 10; Codex audited validity on December 9. | Claude reran every check in the Codex audit, and all reproduced. The December 10 checks used the training seasons only. |
| Dashboard | Claude wrote the three-tab app, its design and its tests. The Accuracy tab follows Aiden's earlier validation tab. | Automated checks on every tab; the Pit Wall chances equal the frozen model's predictions exactly. |
| Report and slides | Claude drafted the report and slides and merged our two drafts into this version, following our written comments. | Numbers were checked against the committed result files. [Sumit and Aiden: describe your own read-through and what you rewrote.]{.mark} |

Table: Table 13. What AI tools did and how we checked it.

## Where the AI got things wrong

Checking mattered, because the AI made mistakes that looked convincing.

- An audit found that an earlier draft overstated how well the model fitted 2026,
  reported the window only for the plain pair, and left out four analyses promised in
  the proposal. All were fixed.
- Tests caught a rounding slip and several code faults. The Codex audit found that
  one missing-outcome figure in the report was wrong, and it was corrected.
- An early prototype looked at some 2025 results before the model was frozen. None
  of its numbers are used, and the decision log records it. [Aiden: say how this
  prototype was produced.]{.mark}
- Late in the project we doubted the model ourselves: the app gave a 93% chance with
  nine cars between at a 1 s gap. A training-only check that we asked for found no
  coding error but a model stretched beyond its data (Section 6.3). We changed the
  apps and the report to match, and removed the cars-between control from the app.

## What we decided ourselves

The AI made proposals, and we made the decisions. Ours included the research question
and its scope (gaps up to 6 s, the rival's delay as a scenario, three-lap success),
the season split and the rule that 2025 is opened only once, the sign-offs for the
freeze and the locked test, labelling the simulation as an illustration, the
comments that shaped this final version, and, once we doubted the full model, keeping
it as the tested model while presenting only the gap, the delay and recent pace as
reliable.

## Our own reasoning

[Sumit: in a short paragraph, in your own words, explain the reasoning that was
yours. For example: why you chose the undercut question, why a three-lap outcome and
a race baseline make sense to you, which AI suggestions you rejected or changed, and
what you checked by hand.]{.mark}

[Aiden: the same, in your own words. If you wrote parts of the introduction or the
assumptions section yourself, say which.]{.mark}
