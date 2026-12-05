# maartenmarsman.com

The source of [maartenmarsman.com](https://maartenmarsman.com), a Quarto website. Every push to `main` rebuilds and publishes it through GitHub Actions.

## Where the content lives

| What | File |
|------|------|
| Homepage (portrait, biography, links, selected publications, software) | `index.qmd` |
| Publications (Publications page and the list on the homepage) | `publications.bib` |
| Software, Teaching | `software/index.qmd`, `teaching/index.qmd` |
| CV (the PDF behind the CV button on the homepage) | `cv/marsman-cv.tex` |
| Colours and fonts | `theme.scss`, `styles.css`, `fonts/` |

## Adding a publication

Paste the BibTeX entry into `publications.bib`, with the title in sentence case. The comment at the top of that file lists the extra fields: `pubstate` for papers that are not out yet, `preprint`, `pdf`, `code`, `data`, `osf`, `tutorial`, `blog` and `slides` for link buttons, and `keywords = {selected}` to show a paper on the homepage. The fields are the same as on the BGM Lab website, so entries can be copied between the two.

Every build first checks the file. An entry with an unclosed brace, a key that is used twice, or no title, author or year stops the build with a message that names the entry, and the published site stays as it was.

## The CV

The CV is a LaTeX document, `cv/marsman-cv.tex`. Its publication lists are drawn from `publications.bib`: the journal articles and book chapters are numbered automatically, submitted manuscripts are left out, and the papers under "Selected publications" are the ones marked `keywords = {selected}`, the same ones the homepage shows. The rest of the CV is edited in the `.tex` file.

Every publish rebuilds the PDF. To build it on your own computer (this needs TeX Live or MacTeX):

```sh
sh scripts/build-cv.sh         # the public version, cv/marsman-cv.pdf
sh scripts/build-cv.sh full    # the full version, cv/private/marsman-cv-full.pdf
```

The public version is the one on the website. The full version also prints the parts kept in `cv/private/`. That folder is neither published nor stored on GitHub, so it exists only on your own computer.

The PDF is not stored in the repository. Run the script before `quarto preview` if the CV button should work in the preview.

## Preview and build

```sh
quarto preview      # live preview
quarto render       # builds the site into _site/
```

## How it works

- `filters/publications.lua` is a shortcode (`{{< publications >}}`) that reads `publications.bib` and builds the list. Each entry has a "Cite" box with the reference in APA style (formatted with `filters/apa.csl`) and as BibTeX. It is adapted from the BGM Lab website.
- `scripts/check-bib.lua` is the check that runs before every build.
- `scripts/build-cv.sh` builds the CV with LuaLaTeX and biber.
- `js/publications.js` is the filter box on the Publications page.
- The fonts are stored in `fonts/`; their licences are in `fonts/LICENSES.md`.
