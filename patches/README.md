Applied in this order to the source inside the official image, by the `Dockerfile`:

1. `01-sandboxed-compiles.patch`: `lcpu-club/overleaf` commit `72d2882`, but with the web module of `ayaka-notes/ayakaleaf-pro` tag `pro-v6.3.0`, which uses the setting names from Overleaf's Toolkit. Adapted for Overleaf 6.4.2 by an LLM coding assistant; the patch header lists the changes.
2. `02-track-changes.patch`: `lcpu-club/overleaf` commit `71cc9ea`, unmodified.
3. `03-symbol-palette.patch`: `ayaka-notes/ayakaleaf-pro` tag `pro-v6.3.0`, only the symbol palette module, unmodified. 117 symbols in 5 categories. That version predates ayaka's handwriting recognition, so none of it is included.
4. `04-reviewers-delete-own-comments.patch`: `yu-i-i/overleaf-cep` commit `2fe0bae`, adjusted to the track changes module above.

Patches 1 to 3 each add a module to `moduleImportSequence` right after the previous one, and patch 4 changes files from patch 2, so they must stay in this order.

To change a patch by hand, get the source with the current patches as one commit each (the version twice, as in the `Dockerfile`):

```bash
ci/port-start.sh 6.4.2 6.4.2 /tmp/port
```

Edit the files in `/tmp/port/new`, then write the patches to a new directory and copy them back:

```bash
ci/port-export.sh /tmp/port /tmp/patches
```
