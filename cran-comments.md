## Submission

This is an update, zuxml 0.1.1. It updates the bundled Expat XML parser from
2.8.4 to 2.11.0, which fixes eleven CVEs, two of which affected zuxml's
handling of malformed UTF-16. It also fixes three bugs:

* Element and attribute names containing U+00AA, U+00B5 or U+00BA are now
  refused in every input encoding.
* An XML declaration may give US-ASCII or ISO-8859-1 under one of its IANA
  aliases.
* Failing to open a URL now raises a classed condition.

`NEWS.md` has the details. Expat's copyright holders new in 2.11.0 are
added to `inst/COPYRIGHTS`; its AUTHORS file, credited in `Authors@R`, is
unchanged.

## Test environments

* local macOS 15.7, R 4.6.2
* GitHub Actions: ubuntu-latest (R release, oldrel-1), macOS-latest (R
  release), windows-latest (R release, R-devel)
* R-hub containers, R-devel: `clang23`, `ubuntu-clang`, `ubuntu-gcc16`

## R CMD check results

0 errors | 0 warnings | 0 notes

On R 4.5 (r-oldrel) only, a NOTE lists `R_GetConnection` and
`R_ReadConnection` as non-API calls, as on the current CRAN check results for
0.1.0. `xml_read()` uses them to read connections. R 4.6 lists them in the
"Experimental API index" of Writing R Extensions, so the NOTE does not appear
on r-release or r-devel.

## Reverse dependencies

We checked both reverse dependencies, zuhttp 0.1.1 (Suggests) and zusbml
0.1.0 (Imports), with `R CMD check` against this version. Both were OK,
with no changes to worse.
