# Kuromoji for iOS — a Swift port of Kuromoji

Copyright 2026 Bui Van Thuong

This product includes software developed at Atilika Inc.

## Original work

    Kuromoji Japanese Morphological Analyzer
    Copyright 2010-2018 Atilika Inc. and contributors

    https://github.com/atilika/kuromoji

    Licensed under the Apache License, Version 2.0.

Authors and contributors of the original work are listed in
[CONTRIBUTORS.md](https://github.com/atilika/kuromoji/blob/master/CONTRIBUTORS.md).

## Statement of changes

This is an **unofficial** derivative work. It is not affiliated with, endorsed
by, or supported by Atilika Inc.

Every file under `Sources/` is a translation of the corresponding Java source
into Swift and has been modified from the original. The substantive changes are:

- The tokenizer runtime and the dictionary compiler were rewritten in Swift.
  Class and method names were adapted to Swift naming conventions; the Java
  builder pattern was replaced with configuration structs; unchecked casts were
  replaced with generics; and `RuntimeException` was replaced with Swift's
  `throws` and a `KuromojiError` type.
- Java `String` semantics are preserved through a `JString` type backed by
  UTF-16 code units, because Swift's `String` indexes by grapheme cluster and
  would otherwise change token boundaries and offsets.
- `ResourceResolver` resolves from bundles, directories or memory rather than
  from the JVM classpath.
- `MultiSearcher` is constructed per search instead of being held on
  `ViterbiSearcher`, which makes multi-tokenization safe to call concurrently.
- FST minimization caches the structural hash of frozen states, and equivalent
  states are matched by equality rather than by taking the first entry of a
  hash bucket.
- `PatriciaTrie` stores nodes in a flat array addressed by index instead of by
  object reference.

The compiled binary dictionary format is unchanged, so dictionaries produced by
either project can be read by either runtime.

A fuller account is in the "How the port maps to the Java source" section of
[README.md](README.md).

## Third-party dictionary data

This repository contains **no** dictionary data. `scripts/build-ipadic.sh`
downloads `mecab-ipadic-2.7.0-20070801` at build time and compiles it locally.

If you redistribute a compiled dictionary — by committing the `.bin` files, or
by shipping them inside an application — you are also distributing data derived
from that source dictionary, and its own terms apply. For IPADIC those terms
come from the Nara Institute of Science and Technology and from ICOT Free
Software, and they require the "NO WARRANTY" provision to always accompany the
distribution. The full text is in
[kuromoji-ipadic/NOTICE.md](https://github.com/atilika/kuromoji/blob/master/kuromoji-ipadic/NOTICE.md)
of the original project, and must be included with any such distribution.
