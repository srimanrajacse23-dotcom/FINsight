# Building the review copy

The committed tables and vector artwork are sufficient to typeset the paper offline with a populated TeX cache. For fresh measurements follow [R9 reproducibility](../documentation/R9_reproducibility.md) first. Use a separate checkout when regenerating tables. Source values are rounded only for presentation. Cross-check the [claim register](supplementary_material.md) before updating text.

From this directory run the following with Tectonic and the official IEEEtran conference class and bibliography style available. First use may fetch TeX packages.

```sh
tectonic --keep-logs finsight_ieee_manuscript.tex
pdfinfo finsight_ieee_manuscript.pdf
pdftoppm -scale-to 1200 -png finsight_ieee_manuscript.pdf /tmp/finsight-review
```

Review all four pages and the BibTeX log. The reference build substituted default fonts for unavailable Times shapes under XeTeX. There were no unresolved citations or overfull box warnings. The publication test matches all cited keys, figure files and referenced labels. The manuscript uses anonymous review metadata. No venue or acceptance is implied.

Figure 1 encodes the ledger design. Figure 2 averages type recalls across rate arms. Figure 3 compares width and coverage. Table I uses detection and seed_intervals, Table II uses detection and Table III converts language proportions into counts out of four. See the corresponding CSVs in tables/. Timings and variable prose are machine-specific.
