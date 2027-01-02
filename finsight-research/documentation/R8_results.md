# R8 · Measured Coach results

The deterministic path matched all 4,500 field references and expected periods. Defined numerical fields had zero absolute error and zero relative error when the denominator was nonzero. All rendered INR and defined percentages passed parsing. There were no unsupported closed-field claims. Some references share the same upstream implementation. These checks establish arithmetic and retrieval consistency only.

Local Ollama 0.40.26 served gemma3:1b, Q4_K_M, digest 8648f39daa8fbf5b18c7b4e6a8fb4990c692751d49917417b8842ca5758e7ffc. The first 12 responses provided zero usable requested fields. Requiring a schema produced 48 integers, two correct among 47 defined targets. None of 36 currency answers were correct. One savings ratio was undefined at zero income. Forcing an integer produced an unsupported number. Missing fields are counted separately from arithmetic errors. This small paired exploratory sample cannot estimate general LLM performance.

The rules generated 708 actions. All passed internal trigger and amount checks. September alerts occurred for 119 users. Top actions were 205 cap reviews and 95 recurring checks. All 205 pressure cases were overruns. There were no projected negative net cases. Both policies covered 100% of the pressure subset. Per-seed bootstrap differences collapsed to [0,0] because every pair agreed. The personalised advantage hypothesis has no support here. Changing the cap to 90% or 110% changed budget-first counts to 252 and 148 respectively.

The 1,950 simulations reconciled. Increased transfers reduced mean health despite saving more because they lowered available cash and changed the active component set. The diagnostic does not establish affordability, solvency or improved wellbeing. Amount errors are in paise and savings-rate errors in basis points. Unusable denotes missing or noninteger output. A forced undefined answer is excluded from arithmetic means.

## local Ollama integer fields

|field|correct|unusable|mean absolute when parsed|
|---|---|---|---|
|expense|0|12|NA|
|net|0|12|NA|
|remaining|0|12|NA|
|saving_rate|0|12|NA|

## schema Ollama integer fields

|field|correct|unusable|mean absolute when parsed|
|---|---|---|---|
|expense|0|0|12286255.58333|
|net|0|0|12316607.66667|
|remaining|0|0|15843701.50000|
|saving_rate|2|0|336536.36364|

## Pressure rule coverage

|profile|eligible|personalised|generic|
|---|---|---|---|
|personal|43|1.00000|1.00000|
|business|45|1.00000|1.00000|
|freelancer|44|1.00000|1.00000|
|merchant|73|1.00000|1.00000|

## What-if scenarios

|scenario|records|mean delta paise|covered|health delta|
|---|---|---|---|---|
|income_loss|300|-2732523.18000|0.71667|-0.65113|
|subscription|300|-80000.00000|0.85333|-0.04937|
|expense_cut|300|1129610.15000|0.88667|0.28387|
|purchase|300|-500000.00000|0.81333|-0.28031|
|emergency|300|-1500000.00000|0.69667|-1.02183|
|save_more|300|-2732523.18000|0.71667|-6.59791|
|rent|150|-159455.92000|0.88667|-0.18284|
