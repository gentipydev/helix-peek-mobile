# The ribosome

![Insulin at 390 pt: decoding, SRP on the signal peptide, the fast middle, the stop codon](ribosome-cutaway.png)

The walk's mRNA page offers "Ribosome ›": the record's translation plays over
the transcript, from the cap to the stop codon, and the chain it made flies
into the protein page. Removed on 2026-11-13, it came back on 2026-12-18 at
the user's word, without the clip export, and was redrawn and retold the same
day. This is what ships.

## What a reader sees

- **The cutaway**, where something happens once: the 40S scanning the 5′ UTR
  with the initiator tRNA, the 60S joining at the start codon, the first two
  cycles, the first residue leaving the tunnel, the first methionine's fate,
  the signal peptide leaving the tunnel, the last cycle and termination.
- **From further off**, through what lies between: the whole mRNA as a track
  (5′ UTR thin, coding sequence thick between its start and stop codons, 3′
  UTR thin), the ribosome running along it as the two subunits drawn small,
  and the chain so far as rows of beads in reading order that fill, in their
  chemistry's colours over their regions' tints. Nothing in it moves but the
  ribosome and the edge the beads are made up to, so however fast a stretch
  plays there is nothing to strobe. The picture turns from one to the other
  over half a beat, played slowly: the cutaway shrinks and fades as the track
  comes up round the ribosome, which keeps its height.
- **Under the canvas**: the sentence for the moment, from `CaptionGenerator`;
  the residues made; and a cell's own time, `In a cell: 10.4 s of 19.5 s`, at
  5.6 residues a second. Through a hurried stretch one sentence holds
  (`Codons 62 to 109 are read the same way, a residue for each: about 5.6 a
  second in a cell. The ribosome passes one exon junction and knocks off its
  complex.`), and the two counts are stepped (1, 2, 5, 10 …) so that neither
  changes more than eight times a second. The box keeps the height of the
  tallest sentence at its width, so the canvas never resizes; past a third of
  the page, at the largest text sizes, it scrolls.
- **The controls**: the shared `TransportBar` with no phase name (the sentence
  names the moment), speeds ½×, 1× and 2×, and the step buttons going from
  landmark to landmark: the exon junctions, the start codon, the first
  residue out, the last decay codon, the signal peptide out and the stop
  codon. A landmark stepped onto inside a hurried stretch says its own
  sentence. The scrubber down the right edge carries the same landmarks.
- **Touch**: a residue, a tRNA, a codon or a base tapped pauses the
  translation and is named where the sentence was (`Phe25 · phenylalanine ·
  insulin B chain`; `tRNA · anticodon 3′-GAC-5′ on codon 3, CUG · brings
  Leu3`; `Codon 44 · …`; `5′ UTR · base 12 of 59 · C`), marked with the
  walk's tracer. A tap on nothing puts the name away and plays on, if it was
  playing. Playing on, or moving, puts a name away too.

## What is drawn that was only computed

- **Signal recognition particle.** Once all of the signal peptide is out of
  the tunnel (`srpWindow`), SRP comes in from above over 1.5 beats and sits on
  the peptide's middle, a cradle round the chain with its lobes and rod on
  the ribosome's side, held there as the chain moves on and shrinking away
  with the trail's end. Its caption was already the record's.
- **Exon junction complexes.** A small block on the mRNA some twenty bases
  upstream of each junction the coding sequence reaches; the ribosome's
  leading edge knocks it off, and it drifts up and ahead as it shrinks to
  nothing. From further off, a tick on the track that lifts off as the
  ribosome passes.
- **The first methionine.** Where residue 2 is small (`initiatorMetClipped`),
  methionine aminopeptidase comes in from the left a beat after the first
  residue leaves the tunnel, cuts, and leaves with the methionine; the chain
  goes on without it. The sentence says so, or that the methionine stays.
- **The last decay codon** (`nmdThresholdCodon`): a landmark on the scrubber,
  and its sentence: a stop there or before it would sit more than 55 bases
  upstream of the last exon junction, and nonsense-mediated decay would
  destroy the mRNA.

## The chain's regions

The signal peptide and each mature chain are sleeves behind the beads, in the
tints the protein and chains pages draw their name bands in (`roleSignal`,
`roleMature1`–`3` by the walk's own ordinal, so copies of one product share
one), with a chip of the region's name in its tint on the side away from the
ribosome. The beads keep their chemistry's colours. A name comes as the
region's fifth residue leaves the tunnel and goes as its last near the
trail's end.

## tRNAs and pairing

Each charged tRNA sets off from beyond the 3′ edge of the canvas in the last
two fifths of the beat before its own and waits beside the A site, higher
than its codon; in its own beat it comes down onto the codon. An emptied one
steps off E as its beat ends and leaves past the 5′ edge in the first half of
the next. Nothing fades in place. The anticodon is a plate of three letters
written 3′ to 5′, each over the codon letter it pairs with, and as it comes
down a tick per hydrogen bond (three for G·C, two for A·U) joins each pair.
The pairing shown is the exact complement: real anticodons wobble at their
first base.

## One visual style

Everything is flat, as the walk's squares and replication's rings are: a face
in one colour, its walls one darker step under it, its edges and seams a
further step (`TranslationInks.sideOf`, `edgeOf`, replication's own steps). No
gradient, highlight, shadow or texture. The lit, folded shell, the sphere
lighting and the interwoven tRNA strands were retired. Each part keeps a
shape of its own: the 60S a dome cut open on its hall and tunnel, the 40S a
slab with the mRNA's channel, the tRNA an L, eRF1 a thick stem with a
shoulder, SRP a cradle with a lobe and rod, the EJC a block, MetAP an open
mouth. Residues are flat discs lettered in the ground, as the walk's squares
are, and square off into their cells in the flight. Every colour is the
theme's or two of the theme's mixed.

## Pace

`TranslationDirector` paces in seconds. A slow beat takes 2.4 s, or as long as
its sentence takes to read (a second and one for every eighteen characters).
A hurried stretch takes a quarter of a second a codon, four to thirty seconds
in all, easing into and out of its speed, and longer only if its sentence
needs it. A 5′ UTR longer than 11 bases a second at 1× allows is scanned from
further off through its middle. Every protein in the catalog so plays in
about two minutes at 1×, 106 to 149 s (insulin 117 s, p53 133 s, dystrophin
134 s); the
restored director's took 139 s for insulin and 74 minutes for dystrophin, its
"slow" beats 84 s each. At 2× the cutaway's cycle is never under 1.2 s, and
no speed above 2× is offered: at 4× the mRNA's letters and the chain's beads
moved over half their spacing a frame.

## Reduced motion and text size

Under reduced motion the controller plays `director.show`, whose phases are
one still a sentence (and, through a hurried stretch, one every five
seconds), each showing its sentence's motion played out. The words, counts
and controls are the same. At twice the text size on a 320 × 568 phone the
canvas keeps over a quarter of the page and every control is on it.

## Frame times

`tool/ribosome_frames.dart` plays five seconds of scanning, the first cycle,
the middle, the signal peptide (or first residue) leaving the tunnel and the
stop codon, then the flight, in a release build, and prints the engine's own
frame times. No Android phone could be used on 2026-12-18 (the one attached
was not authorised for debugging), so this is a macOS release build on Apple
silicon, Impeller on Metal, at 120 Hz: a fast machine, so its numbers are
lower than a mid-range phone's, and before and after are compared on it
alike. Worst frame (build + raster), and frames over 16.7 ms:

| Stretch | Insulin before | Insulin after | Dystrophin before | Dystrophin after |
| --- | --- | --- | --- | --- |
| Scanning | 4.3 ms, 0 | 3.0 ms, 0 | 4.7 ms, 0 | 6.1 ms, 0 |
| First cycle | 29.1 ms, 1 | 4.3 ms, 0 | 42.4 ms, 1 | 8.9 ms, 0 |
| Middle | 13.6 ms, 0 | 5.7 ms, 0 | 12.8 ms, 0 | 14.5 ms, 0 |
| Leaving the tunnel | 13.8 ms, 0 | 4.4 ms, 0 | 13.8 ms, 0 | 7.2 ms, 0 |
| Stop codon | 27.6 ms, 169 | 12.9 ms, 0 | 29.0 ms, 187 | 19.3 ms, 1 |
| Flight | 54.0 ms, 86 | 23.7 ms, 1 | 1,091 ms, 15 | 50.7 ms, 1 |

Mean raster time fell from 5–6 ms to about 1–2 ms through the middle (the lit
shell and gradient spheres went). Before, the stop codon's stretch ran into
the flight within its five seconds, and the flight drew every residue as a
gradient sphere: dystrophin's held one frame for a second. After, the one slow
frame of each flight comes 2.5 to 3.3 s in, once every residue has landed:
the walk's own protein page mounting its canvas afresh as the ribosome is let
go (`_releaseRibosome`), which redraws what is already on screen; the walk's
code is not this change's to touch. Dystrophin's one 19 ms frame at the stop
codon is a single raster frame on the Mac.

Owed: the same run on a mid-range Android phone, release build:

```sh
python3 tool/ribosome_frames_defines.py insulin > /tmp/ribosome_ins.json
flutter run --release -d <device> -t tool/ribosome_frames.dart \
    --dart-define-from-file=/tmp/ribosome_ins.json
```

## Scientific basis

- **Ribosome.** Human 80S: 40S and 60S. The silhouettes are illustrative, not
  an atomic model. [PDB 4V6X](https://www.rcsb.org/structure/4V6X),
  [RCSB ribosome guide](https://pdb101.rcsb.org/motm/121)
- **tRNA.** L-shaped, anticodon at one end, amino acid at the acceptor end.
  [RCSB transfer RNA guide](https://pdb101.rcsb.org/motm/15)
- **Cycle.** Initiator in P, charged tRNAs at A, transfer, translocation
  through P to E; a stop codon read by eRF1, not a tRNA.
  [Translation mechanism](https://www.ncbi.nlm.nih.gov/books/NBK9849/)
- **SRP** binds a signal sequence once it emerges from the exit tunnel.
- **EJCs** sit about 20–24 nt upstream of exon–exon junctions and are
  displaced by the first ribosome.
- **Methionine aminopeptidase** removes the initiator Met when residue 2 is
  small (G, A, S, C, T, P, V).
- **NMD**: a stop more than 50–55 nt upstream of the last exon junction
  triggers decay; the app uses 55 (`lib/core/biology/nmd.dart`).
- **Rate**: 5.6 residues a second, a typical human elongation rate.
- **Amino-acid colours**: the walk's seven chemistries (Zappo's grouping in
  the app's own palette). [Jalview colour schemes](https://www.jalview.org/help/html/colourSchemes/index.html)

## Deliberate simplifications

- A fixed 35-residue tunnel; compressed beads inside it.
- A bounded trail of the chain past the tunnel, with a count of what is
  beyond it; from further off, the whole chain.
- Elongation factors, GTP, wobble pairing, hybrid states and the
  SRP-receptor hand-off are left out; SRP's arrest of elongation is not
  drawn.
- A single ribosome; no polysome.

## Checks

- `test/shared/ribosome/translation_smoothness_test.dart`: every catalog
  protein at 60 frames a second, 1× (390 pt) and 2× (390 and 320 pt): nothing
  appears or vanishes in place, moves over 4 pt (1×) or 8 pt (2×) a frame, or
  blinks; the mRNA's letters scroll under half their width a frame; every
  sentence is on screen as long as it takes to read; neither count changes
  more than ten times in any second; and the cutaway is never played faster
  than a followable cycle.
- `translation_timeline_test`, `caption_generator_test` (with the director),
  `translation_painter_test` (tRNA travel, taps), `translation_player_test`
  (captions, clock, landmarks, speeds, taps, canvas size, reduced motion,
  large text), `transport_bar_steps_test` (the default steps pinned),
  `ribosome_walk_test` and `ribosome_landing_test`.
- `RIBOSOME_DESIGN_SHOTS=<dir> flutter test test/ribosome_design_render_check.dart`
  writes insulin and dystrophin at 390 and 320 pt: scanning, decoding, the
  fast middle, the signal peptide out, the stop codon, the flight, the turn,
  SRP bound, the methionine clipped and a tRNA named.
