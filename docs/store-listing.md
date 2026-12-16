# Google Play store listing

Text for Play Console → Grow → Store presence → Main store listing. Play's limits are
in brackets. Keep every claim here
true to the shipped app, and change this file when the app changes.

## App name [30]

```
HelixPeek AI
```

## Short description [80]

```
One protein from gene to fold, with ESM-2, AlphaGenome and ClinVar on the way.
```

## Full description [4000]

```
HelixPeek AI walks one human protein from its gene to its folded structure, page by page, and lays the evidence on the molecule it describes.

THE WALK
Gene, mRNA, protein, mature chains, fold. Each page is drawn from the protein's GenBank record: exons and introns at their real lengths, splicing, translation, signal peptides and propeptides cleaved, disulfide bridges closed. The walk ends on the 3D structure, which folds in four steps from the deposited model: hydrophobic collapse, helices, strands, bridges.

THE EVIDENCE
• ESM-2 (650M): a constraint score for every residue and every substitution.
• AlphaGenome variant impact (AVI): predicted effect of single-base changes across the gene.
• ClinVar: submitted classifications, placed on the base or residue they name.
Tap a base or a residue to see what each source says about it, and compare the model scores against each other and against ClinVar.

BUILD ANY PROTEIN
Beyond the curated set, search the reviewed human proteome and build a protein on demand: its record, ESM-2, AlphaGenome and ClinVar tracks, and its fold (an experimental PDB entry chosen by rule, or AlphaFold DB's model where none passes). Progress shows step by step; a build can be stopped, kept or discarded.

ZOOM
From the body down to the gene's DNA: the organs where its RNA is raised (Expression Atlas), a specimen of the organ, a tissue section, the cell, the nucleus, a metaphase chromosome, the band, the gene's chromatin and its double helix.

DNA REPLICATION
A guided tour of a human origin of replication, from licensing to two forks. ORC, Cdc6 and Cdt1 load two MCM2–7 rings; Cdc45 and GINS fire them as CMG helicases; then one fork is followed through two Okazaki fragments: RPA, topoisomerase II, primase and Pol α, PCNA loaded by RFC, Pol ε and Pol δ, FEN1 and DNA ligase I. Play it, step by chapter or scrub. The sequence is illustrative, and every source is linked.

PEPTIDE LANGUAGE MODEL
A small transformer trained on the curated proteins' peptides, played back from one recorded run, stage by stage: tokens, embeddings, attention, feed-forward, prediction, loss, backpropagation, AdamW updates, and 200 training steps. Every number on screen is the run's own.

HOW TO USE
A four-card guide opens on first launch, and again from "How to use" on the home screen: picking a protein, the walk's pages, the evidence a tap opens, and the zoom.

PRIVACY
No account, no ads, no analytics, no tracking.

Sources: NCBI GenBank and ClinVar, UniProt, RCSB PDB, AlphaFold DB (CC BY 4.0), EMBL-EBI Expression Atlas (CC BY 4.0), Meta's ESM-2, and Google DeepMind's AlphaGenome, used under its Output Terms.

HelixPeek AI is for research and education. It is not a medical device and does not give medical advice or diagnoses.
```

## Console fields

- **App category:** Education. (Medical would bring Play's health-app declarations,
  and the app makes no clinical claim.)
- **Tags:** Science, Education.
- **Contact:** the developer email is required by Play and shown publicly; website
  optional (the GitHub Pages site works).
- **Privacy policy:** <https://gentipydev.github.io/helix-peek-mobile/privacy>.

## Graphics (`store/play/`)

Made 2026-11-19 from the app on the iPhone 17 Pro simulator, iOS status bar and home
indicator cropped off (1206 × 2412, Play's 2:1 limit), every protein HBB.

- `icon-512.png`: the app icon (iOS's 1024 master), 512 × 512, 32-bit.
- `feature-graphic-1024x500.png`: the home screen's helix and wordmark.
- `screenshots/`, in listing order: gene page, ESM-2 on the protein page, the residue
  sheet at Glu7, the fold (PDB 2DN1), the ClinVar page, the zoom's bone-marrow stop,
  chromosome 11, the Peptide LM's Tokenise stage.

Retake them after a visible change to those pages. 1.1.0 changes none of them: it
adds DNA Replication and the guide, and two entries to the home screen, which no
screenshot shows (the feature graphic is the helix and the wordmark alone). Neither
addition has a screenshot here. Play takes eight phone screenshots at most, so one
of these would give way to it.
