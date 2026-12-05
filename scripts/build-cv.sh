#!/bin/sh
# Builds the CV from cv/marsman-cv.tex and publications.bib.
#
#   sh scripts/build-cv.sh         the public version, cv/marsman-cv.pdf
#   sh scripts/build-cv.sh full    the full version, cv/private/marsman-cv-full.pdf
#
# The public version is the one behind the CV button on the website. The full
# version also prints the parts kept in cv/private/. That folder is neither
# published nor stored on GitHub.
#
# LaTeX runs in a temporary folder, so that its intermediate files stay out of
# the site folder. Only the finished PDF is copied back. It needs a TeX
# installation with latexmk, LuaLaTeX and biber (TeX Live or MacTeX).
set -e
PATH="/Library/TeX/texbin:$PATH"

site="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

case "${1:-public}" in
  public) job=marsman-cv;      pre='';               out="$site/cv/$job.pdf" ;;
  full)   job=marsman-cv-full; pre='\def\fullcv{}'; out="$site/cv/private/$job.pdf" ;;
  *) echo "Use: sh scripts/build-cv.sh [full]"; exit 1 ;;
esac

mkdir "$work/cv"
cp "$site/cv/marsman-cv.tex" "$work/cv/"
cp "$site/publications.bib" "$work/"
if [ "$job" = marsman-cv-full ]; then
  mkdir "$work/cv/private"
  cp "$site"/cv/private/*.tex "$work/cv/private/"
fi

cd "$work/cv"
if ! latexmk -lualatex -interaction=nonstopmode -halt-on-error \
     -jobname="$job" -pretex="$pre" -usepretex marsman-cv.tex > build.log 2>&1; then
  tail -n 40 build.log
  echo "The CV did not build. The last lines of the LaTeX log are shown above."
  exit 1
fi

mkdir -p "$(dirname "$out")"
cp "$job.pdf" "$out"
echo "Built ${out#$site/}"
