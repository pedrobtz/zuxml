test_that("UTF-8 round-trips including astral characters", {
  doc <- xml_parse("<a>naïve café 中文 \U0001F600</a>")
  expect_identical(xml_text(xml_root(doc)), "naïve café 中文 \U0001F600")
  expect_identical(Encoding(xml_text(xml_root(doc))), "UTF-8")
})

test_that("windows-1252 is transcoded through iconv", {
  # Expat handles only UTF-8/UTF-16/ISO-8859-1/US-ASCII, and windows-1252 is
  # common in real RSS. Design section 10.
  raw1252 <- as.raw(c(0x3c, 0x61, 0x3e,             # <a>
                      0x93, 0x71, 0x94,             # curly-quoted q
                      0x97,                         # em dash
                      0x3c, 0x2f, 0x61, 0x3e))      # </a>
  doc <- xml_parse(raw1252, encoding = "windows-1252")
  txt <- xml_text(xml_root(doc))
  expect_identical(Encoding(txt), "UTF-8")
  expect_true(grepl("“", txt))
  expect_true(grepl("—", txt))
})

test_that("ISO-8859-1 is handled natively by the parser", {
  raw <- c(charToRaw('<?xml version="1.0" encoding="ISO-8859-1"?><a>'),
           as.raw(0xe9), charToRaw("</a>"))
  doc <- xml_parse(raw)
  expect_identical(xml_text(xml_root(doc)), "é")
})

test_that("UTF-16 input is detected from its byte-order mark", {
  utf16 <- iconv(list(charToRaw("<a>hi</a>")), from = "UTF-8",
                 to = "UTF-16", toRaw = TRUE)[[1]]
  doc <- xml_parse(utf16)
  expect_identical(xml_text(xml_root(doc)), "hi")
})

test_that("an unusable encoding name is a clean encoding error", {
  expect_error(xml_parse(charToRaw("<a/>"), encoding = "definitely-not-real"),
               class = "zuxml_encoding_error")
})

test_that("malformed UTF-8 is rejected, never silently replaced", {
  bad <- c(charToRaw("<a>"), as.raw(0xff), as.raw(0xfe), charToRaw("</a>"))
  expect_error(xml_parse(bad), class = "zuxml_error")
})

test_that("a truncated multibyte sequence is rejected", {
  bad <- c(charToRaw("<a>"), as.raw(0xe4), as.raw(0xb8), charToRaw("</a>"))
  expect_error(xml_parse(bad), class = "zuxml_error")
})

test_that("a latin1-marked string parses to the same bytes in any locale", {
  # charToRaw() hands back bytes in the string's own encoding, and paste()
  # falls back to the native one when it has to pick, so declaring the result
  # UTF-8 corrupted non-ASCII content everywhere except a UTF-8 locale.
  # <a>caf.</a> with a latin1 e-acute.
  latin1 <- latin1_str(c(0x3c, 0x61, 0x3e, 0x63, 0x61, 0x66, 0xe9,
                         0x3c, 0x2f, 0x61, 0x3e))
  expect_identical(Encoding(latin1), "latin1")

  utf8 <- as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9))
  expect_identical(charToRaw(xml_text(xml_root(xml_parse(latin1)))), utf8)
  in_c_locale(
    expect_identical(charToRaw(xml_text(xml_root(xml_parse(latin1)))), utf8))
})

test_that("a latin1-marked string cannot smuggle markup into content", {
  # In a C locale paste() rendered the unrepresentable byte as the literal
  # escape "<e9>", which the parser then read as an element: text silently
  # became structure. The comment keeps the document well-formed either way,
  # which is what made the old failure silent rather than an error.
  # <a><!--caf.--><b>x</b></a> with a latin1 e-acute.
  latin1 <- latin1_str(c(0x3c, 0x61, 0x3e, 0x3c, 0x21, 0x2d, 0x2d, 0x63,
                         0x61, 0x66, 0xe9, 0x2d, 0x2d, 0x3e, 0x3c, 0x62,
                         0x3e, 0x78, 0x3c, 0x2f, 0x62, 0x3e, 0x3c, 0x2f,
                         0x61, 0x3e))
  check <- function() {
    kids <- xml_children(xml_root(xml_parse(latin1)))
    expect_identical(xml_type(kids), c("comment", "element"))
    expect_identical(charToRaw(xml_text(kids[1])),
                     as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9)))
  }
  check()
  in_c_locale(check())
})

test_that("common aliases of Expat's encodings are accepted", {
  # Expat knows only its own spelling of each name, and the aliases were
  # passed through untranslated, so encoding = "latin1" failed as unknown.
  latin1 <- as.raw(c(charToRaw("<a>"), 0xe9, charToRaw("</a>")))
  for (enc in c("latin1", "LATIN1", "ISO-8859-1", "iso-8859-1")) {
    doc <- xml_parse(latin1, encoding = enc)
    expect_identical(xml_text(xml_root(doc)), "é", info = enc)
  }
  for (enc in c("UTF8", "utf-8", "ASCII", "us-ascii")) {
    expect_s3_class(xml_parse(charToRaw("<a>x</a>"), encoding = enc),
                    "zuxml_document")
  }
})

test_that("a name is refused alike in every encoding (#96)", {
  # Expat 2.8.4's Latin-1 table, which its UTF-16 decoder also used below
  # U+0100, took U+00AA, U+00B5 and U+00BA for name characters. XML 1.0 does
  # not (5th edition NameStartChar and NameChar; 4th edition Appendix B), and
  # neither did Expat's UTF-8 decoder. So <ª/> read as Latin-1 parsed, and
  # serialized as UTF-8 it could not be read back. Expat 2.11.0 fixed the
  # table (libexpat #1507), and this test keeps a re-vendor honest: undoing
  # that fix fails it (#122). The oracle is the specification's own ranges
  # for U+0080 to U+00FF, under every encoding and in every place a name
  # occurs.
  start_ok <- function(cp) {
    (cp >= 0xC0 && cp <= 0xD6) || (cp >= 0xD8 && cp <= 0xF6) || cp >= 0xF8
  }
  encode <- function(s, enc) {
    switch(enc,
      "UTF-8" = charToRaw(s),
      "ISO-8859-1" = c(
        charToRaw('<?xml version="1.0" encoding="ISO-8859-1"?>'),
        iconv(s, "UTF-8", "latin1", toRaw = TRUE)[[1]]
      ),
      "UTF-16LE" = c(as.raw(c(0xff, 0xfe)),
                     iconv(s, "UTF-8", "UTF-16LE", toRaw = TRUE)[[1]]),
      "UTF-16BE" = c(as.raw(c(0xfe, 0xff)),
                     iconv(s, "UTF-8", "UTF-16BE", toRaw = TRUE)[[1]])
    )
  }
  # "ok", or the class of the error.
  outcome <- function(bytes, ...) {
    tryCatch({
      xml_parse(bytes, ...)
      "ok"
    }, zuxml_error = function(e) class(e)[[1]])
  }
  # Each place, with the parse options it is tried under and what a valid
  # and an invalid name give there. Dropping comments and PIs must not
  # change the answer (#108); a DOCTYPE name is checked whether or not
  # DOCTYPE is allowed, so the error class matches UTF-8 in both (#105).
  places <- list(
    element = list("<%s/>", list(), "ok", "zuxml_parse_error"),
    attribute = list("<r %s='1'/>", list(), "ok", "zuxml_parse_error"),
    pi_target = list("<r><?%s?></r>", list(), "ok", "zuxml_parse_error"),
    pi_dropped = list("<r><?%s?></r>", list(comments = FALSE, pis = FALSE),
                      "ok", "zuxml_parse_error"),
    prefix = list("<%s:r xmlns:%1$s='u'/>", list(), "ok", "zuxml_parse_error"),
    unused_prefix = list("<r xmlns:%s='u'/>", list(), "ok",
                         "zuxml_parse_error"),
    doctype = list("<!DOCTYPE %s><r/>", list(allow_doctype = TRUE), "ok",
                   "zuxml_parse_error"),
    doctype_refused = list("<!DOCTYPE %s><r/>", list(allow_doctype = FALSE),
                           "zuxml_doctype_error", "zuxml_parse_error")
  )
  wrong <- character()
  for (cp in 0x80:0xFF) {
    ch <- intToUtf8(cp)
    for (pos in c("start", "after")) {
      name <- if (pos == "start") ch else paste0("a", ch)
      valid <- start_ok(cp) || (pos == "after" && cp == 0xB7)
      for (place in names(places)) {
        pl <- places[[place]]
        doc <- sprintf(pl[[1]], name)
        want <- if (valid) pl[[3]] else pl[[4]]
        for (enc in c("UTF-8", "ISO-8859-1", "UTF-16LE", "UTF-16BE")) {
          got <- do.call(outcome, c(list(encode(doc, enc)), pl[[2]]))
          if (got != want) {
            wrong <- c(wrong, sprintf("U+%04X %s %s %s: %s", cp, pos, place,
                                      enc, got))
          }
        }
      }
    }
  }
  expect_identical(wrong, character())
})

test_that("U+00AA, U+00B5 and U+00BA stay legal outside names (#96)", {
  # The refusal above is for names only: in an attribute value, a comment,
  # PI data and text they are ordinary characters, and a Latin-1 document
  # carrying them serializes to UTF-8 that parses back to the same tree.
  latin1 <- as.raw(c(
    charToRaw('<?xml version="1.0" encoding="ISO-8859-1"?><r a'),
    0xb7, charToRaw('="'), 0xaa, charToRaw('"><!--'), 0xb5,
    charToRaw('--><?p '), 0xba, charToRaw('?>'), 0xe9, charToRaw("</r>")
  ))
  doc <- xml_parse(latin1)
  again <- xml_parse(xml_serialize(doc))
  expect_identical(xml_serialize(again), xml_serialize(doc))
  expect_identical(xml_attr(xml_root(again), "a·"), "ª")
})

test_that("a declaration may name US-ASCII or ISO-8859-1 by an alias (#84)", {
  # NONMEM writes encoding="ASCII", which Expat knew only as US-ASCII. The
  # oracle is the canonical name: under every alias, each body must give
  # what it gives, the same tree or the same error class. The aliases are
  # IANA's registered ones for each charset, plus "ASCII", less the two with
  # a colon (ISO_646.irv:1991, ISO_8859-1:1987), which XML's EncName cannot
  # spell.
  outcome <- function(enc, body) {
    bytes <- c(charToRaw(sprintf('<?xml version="1.0" encoding="%s"?>', enc)),
               body)
    tryCatch(xml_serialize(xml_parse(bytes)),
             zuxml_error = function(e) class(e)[[1]])
  }
  bodies <- list(
    ascii = charToRaw("<r a='1'>x<!--c--><?p d?></r>"),
    high_text = as.raw(c(charToRaw("<r>"), 0xe9, charToRaw("</r>"))),
    high_name = as.raw(c(charToRaw("<r"), 0xe9, charToRaw("/>"))),
    name_aa = as.raw(c(charToRaw("<r"), 0xaa, charToRaw("/>")))
  )
  aliases <- list(
    "US-ASCII" = c("ASCII", "ascii", "ANSI_X3.4-1968", "iso-ir-6",
                   "ANSI_X3.4-1986", "ISO646-US", "us",
                   "IBM367", "cp367", "csASCII"),
    "ISO-8859-1" = c("iso-ir-100", "ISO_8859-1",
                     "latin1", "LATIN1", "l1", "IBM819", "CP819",
                     "csISOLatin1")
  )
  for (canonical in names(aliases)) {
    for (body in names(bodies)) {
      want <- outcome(canonical, bodies[[body]])
      for (alias in aliases[[canonical]]) {
        expect_identical(outcome(alias, bodies[[body]]), want,
                         info = paste(alias, body))
      }
    }
  }
  # The canonical outcomes themselves, so a change to both sides together
  # still shows.
  expect_identical(outcome("US-ASCII", bodies$high_text),
                   "zuxml_parse_error")
  expect_identical(outcome("ISO-8859-1", bodies$high_text), "<r>\u00e9</r>")
})

test_that("an alias in a UTF-16 document is refused as its name is (#104)", {
  # Expat refuses a known single-byte name declared in a UTF-16 document.
  # An alias went to the unknown-encoding handler instead, which accepted it,
  # and Expat switched to a single-byte map right after the declaration: a
  # UTF-16 declaration followed by ASCII bytes parsed as that ASCII. The
  # oracle is the canonical name again, now in every 16-bit container, with
  # the rest of the document in UTF-16 or smuggled in as single bytes.
  utf16 <- function(s, be) {
    iconv(s, "UTF-8", if (be) "UTF-16BE" else "UTF-16LE", toRaw = TRUE)[[1]]
  }
  outcome <- function(enc, be, bom, rest_utf16) {
    decl <- sprintf('<?xml version="1.0" encoding="%s"?>', enc)
    body <- "<r a='1'>hi!</r>"
    bytes <- c(
      if (bom) as.raw(if (be) c(0xfe, 0xff) else c(0xff, 0xfe)),
      utf16(decl, be),
      if (rest_utf16) utf16(body, be) else charToRaw(body)
    )
    tryCatch(xml_serialize(xml_parse(bytes)),
             zuxml_error = function(e) class(e)[[1]])
  }
  aliases <- list("US-ASCII" = c("ASCII", "us", "cp367"),
                  "ISO-8859-1" = c("latin1", "l1", "CP819"))
  for (canonical in names(aliases)) {
    for (be in c(FALSE, TRUE)) for (bom in c(TRUE, FALSE)) {
      for (rest_utf16 in c(TRUE, FALSE)) {
        want <- outcome(canonical, be, bom, rest_utf16)
        expect_identical(want, "zuxml_encoding_error")
        for (alias in aliases[[canonical]]) {
          expect_identical(outcome(alias, be, bom, rest_utf16), want,
                           info = paste(alias, be, bom, rest_utf16))
        }
      }
    }
  }
  # The byte-order mark arriving one byte per feed: the parser has to have
  # seen both bytes by the time Expat reads the declaration.
  smuggled <- c(as.raw(c(0xff, 0xfe)),
                utf16('<?xml version="1.0" encoding="latin1"?>', FALSE),
                charToRaw("<r/>"))
  expect_identical(zux_event_log(smuggled, chunk = 1L)$status,
                   zux_event_log(smuggled)$status)
  expect_identical(zux_event_log(smuggled)$status,
                   "invalid or unsupported encoding")
})

test_that("other unknown encoding names stay an encoding error (#84)", {
  # Only the single-byte aliases are mapped. A near miss is not one, and
  # neither is a UTF-8 spelling Expat does not know: the encoding argument
  # overrides it.
  for (enc in c("ASCII7", "latin-1", "UTF8", "x-unknown")) {
    bytes <- charToRaw(sprintf('<?xml version="1.0" encoding="%s"?><r/>',
                               enc))
    expect_error(xml_parse(bytes), class = "zuxml_encoding_error", info = enc)
  }
  bytes <- charToRaw('<?xml version="1.0" encoding="UTF8"?><r>x</r>')
  expect_identical(xml_text(xml_root(xml_parse(bytes, encoding = "UTF-8"))),
                   "x")
})

test_that("xml_read() reads a file declared as ASCII, as NONMEM writes (#84)", {
  path <- tempfile(fileext = ".xml")
  on.exit(unlink(path), add = TRUE)
  writeBin(charToRaw(paste0(
    '<?xml version="1.0" encoding="ASCII"?>\n',
    '<nm:output xmlns:nm="http://namespaces.oreilly.com/xmlnut/nm">',
    '<nm:theta>1.5</nm:theta></nm:output>'
  )), path)
  doc <- xml_read(path)
  expect_identical(xml_text(xml_find(doc, "theta")), "1.5")
})

test_that("an isolated UTF-16 surrogate is a parse error (#122)", {
  # CVE-2026-93990 (Expat 2.8.5) and CVE-2026-134703 (2.11.0): a high
  # surrogate not followed by a low one was accepted, and with the next unit
  # decoded as one character, so D800 0061 arrived as U+10061. Malformed
  # UTF-16 must not become valid, different text, in any position.
  units <- function(...) {
    u <- c(...)
    as.raw(as.vector(rbind(u %% 256L, u %/% 256L)))
  }
  le <- function(...) c(as.raw(c(0xff, 0xfe)), units(...))
  lt <- 0x3c; gt <- 0x3e; r <- 0x72; sl <- 0x2f; a <- 0x61; q <- 0x22
  eq <- 0x3d; sp <- 0x20
  docs <- list(
    text_then_char = le(lt, r, gt, 0xD800, a, lt, sl, r, gt),
    text_then_tag = le(lt, r, gt, 0xD800, lt, sl, r, gt),
    text_at_end = le(lt, r, gt, a, 0xD800),
    lone_low = le(lt, r, gt, 0xDC00, a, lt, sl, r, gt),
    attribute = le(lt, r, sp, a, eq, q, 0xD800, a, q, sl, gt)
  )
  for (nm in names(docs)) {
    expect_error(xml_parse(docs[[nm]]), class = "zuxml_parse_error",
                 info = nm)
  }
  # A real pair still decodes: U+1F600 is D83D DE00.
  ok <- le(lt, r, gt, 0xD83D, 0xDE00, lt, sl, r, gt)
  expect_identical(xml_text(xml_root(xml_parse(ok))), "\U0001F600")
})

test_that("names use the XML 1.0 fifth-edition classes (#122)", {
  # U+1200 (Ethiopic) is a NameStartChar in the fifth edition
  # ([#x37F-#x1FFF]) but not in the fourth, whose classes are Unicode 2.0's.
  # Expat 2.8.4 refused it in UTF-8 and UTF-16 alike; 2.11.0 accepts it.
  name <- "ሀሀ"
  doc <- paste0("<", name, " ", name, "=\"v\"/>")
  utf16le <- c(as.raw(c(0xff, 0xfe)), iconv(doc, "UTF-8", "UTF-16LE",
                                             toRaw = TRUE)[[1]])
  for (input in list(utf8 = doc, utf16le = utf16le)) {
    root <- xml_root(xml_parse(input))
    expect_identical(xml_name(root), name)
    expect_identical(xml_attr(root, name), "v")
  }
})
