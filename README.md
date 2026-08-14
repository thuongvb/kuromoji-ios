# Kuromoji for iOS

[![CI](https://github.com/thuongvb/kuromoji-ios/actions/workflows/ci.yml/badge.svg)](https://github.com/thuongvb/kuromoji-ios/actions/workflows/ci.yml)
[![Swift 5.10+](https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white)](https://swift.org)
[![Platforms](https://img.shields.io/badge/Platforms-iOS%20|%20macOS%20|%20tvOS%20|%20watchOS-lightgrey)](#)
[![License](https://img.shields.io/badge/License-Apache%202.0-blue)](LICENSE.md)

A Swift port of [Kuromoji](https://github.com/atilika/kuromoji), the Japanese
morphological analyzer — the same library the Android/JVM version provides,
rewritten for Apple platforms. It does word segmentation, part-of-speech
tagging, lemmatization and readings.

> **Unofficial port.** Not affiliated with, endorsed by, or supported by
> Atilika Inc. The original Kuromoji is
> Copyright 2010-2018 Atilika Inc. and contributors, licensed under the
> Apache License 2.0. See [NOTICE.md](NOTICE.md) for the statement of changes.

Nothing here calls into Java: both the tokenizer **and** the dictionary
compiler are Swift, so no JDK or Maven is needed at any point.

- Runtime: iOS 13+, macOS 10.15+, tvOS 13+, watchOS 6+, Mac Catalyst 13+
- Toolchain: Swift 5.10+ (Xcode 15.3+)
- Binary dictionary format: byte-for-byte identical to the Java version, so
  dictionaries compiled by either toolchain work with either runtime

## Quick start

### 1. Add the package

```swift
.package(url: "https://github.com/thuongvb/kuromoji-ios", from: "1.0.0")
```

then depend on the `KuromojiIPADIC` product:

```swift
.target(name: "MyApp", dependencies: [
    .product(name: "KuromojiIPADIC", package: "kuromoji-ios")
])
```

### 2. Build the dictionary

The dictionary is not checked in — it is ~50 MB and derives from the MeCab
IPADIC sources, which carry their own licence (see [NOTICE.md](NOTICE.md)).
Build it once:

```bash
./scripts/build-ipadic.sh
```

That downloads `mecab-ipadic-2.7.0-20070801`, compiles it, and writes the eight
`.bin` files into `Sources/KuromojiIPADIC/IPADICDictionary/`.

### 3. Tokenize

```swift
import KuromojiIPADIC

let tokenizer = try IPADICTokenizer()

for token in tokenizer.tokenize("お寿司が食べたい。") {
    print(token.surface, token.partOfSpeechLevel1, token.baseForm, token.reading)
}
```

```
お    接頭詞  お     オ
寿司  名詞    寿司   スシ
が    助詞    が     ガ
食べ  動詞    食べる タベ
たい  助動詞  たい   タイ
。    記号    。     。
```

Loading the dictionary takes a moment and tens of megabytes of memory. Build
one tokenizer and share it — instances are immutable after construction and
safe to use from several threads at once.

## Usage

### Where the dictionary comes from

Embedding a 50 MB dictionary in an app binary is often the wrong trade, so the
source is explicit:

```swift
// From the package's own bundle (the default)
try IPADICTokenizer()

// From a directory you downloaded at runtime
try IPADICTokenizer(dictionary: .directory(url))

// From your own bundle
try IPADICTokenizer(dictionary: .bundle(.main, subdirectory: "Dictionary"))

// From anywhere else -- implement ResourceResolver
try IPADICTokenizer(dictionary: .resolver(myResolver))
```

### Configuration

```swift
var configuration = IPADICTokenizer.Configuration()
configuration.mode = .search          // split compound nouns
configuration.isSplitOnNakaguro = true
configuration.userDictionary = try .ipadic(contentsOf: userDictionaryURL)

let tokenizer = try IPADICTokenizer(configuration: configuration)
```

Modes match the Java `Tokenizer.Builder`:

| Mode | Behaviour |
| --- | --- |
| `.normal` | Default segmentation |
| `.search` | Splits compound nouns (複合名詞) into their parts |
| `.extended` | As `.search`, plus unigram tokens for unknown terms |

### User dictionaries

Same CSV format as the Java version — either four fields
(`surface,segmentation,readings,part-of-speech`) or a full entry with all nine
IPADIC features:

```swift
let userDictionary = try UserDictionary.ipadic(text: """
    日本経済新聞,日本 経済 新聞,ニホン ケイザイ シンブン,カスタム名詞
    """)
```

### Token positions

`token.position` is a UTF-16 offset, matching the Java API. That is also the
unit `NSRange` uses, so highlighting is direct:

```swift
let attributed = NSMutableAttributedString(string: text)
for token in tokenizer.tokenize(text) where token.partOfSpeechLevel1 == "名詞" {
    attributed.addAttribute(.foregroundColor, value: UIColor.systemBlue, range: token.nsRange)
}
```

### N-best tokenizations

```swift
for alternative in tokenizer.multiTokenizeNBest("東京都", n: 3) {
    print(alternative.map(\.surface))
}
```

### Debugging a segmentation

```swift
let dot = tokenizer.debugTokenize("お寿司が食べたい。")  // Graphviz DOT
```

## Compiling other dictionaries

`kuromoji-build` compiles any MeCab-format source directory:

```bash
swift run -c release kuromoji-build <source-dir> <output-dir> [encoding]
```

`encoding` is `euc-jp` (the default), `utf-8` or `shift-jis`. The source
directory needs the same files the Java compiler expects: `*.csv`, `char.def`,
`unk.def` and `matrix.def`.

The port covers IPADIC's column layout. Other dictionaries in the Java
repository (JUMANDIC, NAIST jdic, UniDic and the NEologd variants) differ only
in how CSV columns map to features — subclass
`TokenInfoDictionaryCompilerBase` and override `parse(_:)`, then subclass
`DictionaryCompilerBase`, mirroring `IPADICTokenInfoDictionaryCompiler`.

## Building an XCFramework

Only needed for projects that do not use Swift Package Manager:

```bash
./scripts/build-xcframework.sh
```

This writes `Kuromoji.xcframework` and `KuromojiIPADIC.xcframework` (iOS
device, iOS Simulator, macOS) into `build/`. An XCFramework carries no resource
bundle, so add `Sources/KuromojiIPADIC/IPADICDictionary` to your app target as a
folder reference and load it with `.directory(...)`.

## How the port maps to the Java source

| Java | Swift | Notes |
| --- | --- | --- |
| `TokenizerBase`, `TokenBase` | `TokenizerBase<Token>`, `TokenBase` | Generic over the token type instead of unchecked casts |
| `TokenizerBase.Builder` | `IPADICTokenizer.Configuration` | A struct of options rather than a builder |
| `ipadic.Tokenizer` / `ipadic.Token` | `IPADICTokenizer` / `IPADICToken` | |
| `dict.Dictionary` | `MorphologicalDictionary` | Renamed to avoid shadowing `Swift.Dictionary` |
| `fst.FST`, `fst.Bits` | `FST`, `Bits` | Same byte layout |
| `fst.Builder`, `fst.Compiler` | `FSTBuilder`, `FSTCompiler` | |
| `compile.*` | `KuromojiDictionaryCompiler` module | Separate module, not linked into the app |
| `ResourceResolver` (classpath) | `ResourceResolver` (bundle/directory/memory) | |
| `java.lang.String` | `JString` | UTF-16 code units, so offsets match Java exactly |
| `ByteBuffer`, `DataInput/OutputStream` | `ByteBuffer`, `DataInput`/`DataOutput` | Big-endian, incl. Java's modified UTF-8 |

### Deliberate differences

- **Strings.** Swift's `String` indexes by grapheme cluster, which would change
  token boundaries and offsets for combining marks and surrogate pairs.
  `JString` wraps `[UInt16]` so segmentation and `position` match Java.
- **Errors.** Java throws `RuntimeException` for a missing or malformed
  dictionary; the Swift API uses `throws` with `KuromojiError`.
- **Thread safety.** `MultiSearcher` holds per-search mutable state and is a
  field of `ViterbiSearcher` in Java, which makes `multiTokenize` unsafe to call
  concurrently there. Here it is created per call, so every public method on a
  tokenizer is concurrency-safe.
- **FST minimization.** The Java state hash walks the whole sub-DAG on every
  call; frozen states here cache their structural hash. Equal states still
  compare equal, so the compiled FST is unchanged.
- **Dead-end state lookup.** `Builder.findEquivalentState` in Java returns the
  first entry of a hash bucket for a state with no arcs, without checking
  equality. The port checks equality, which gives the same answer and stays
  correct under a hash collision.
- **`PatriciaTrie`.** Nodes live in a flat array addressed by index instead of
  by object reference, because the Java root is self-referencing and would
  create an ARC cycle.

### Faithfully preserved quirks

These look like bugs but are kept so both runtimes agree:

- `DictionaryEntryLineParser.parseLine` does not unescape the **last** field.
- In `.extended` mode, unigram nodes for unknown words are appended to the end
  of the result rather than spliced into position.
- The FST state-type byte reserves bits 3–4 for the output width, so an output
  needing four bytes (a dictionary with more than ~16M surface forms) would not
  round-trip.

## Testing

```bash
swift test
```

The tests compile a miniature dictionary from source at runtime and exercise
the whole pipeline — FST construction, the binary format, segmentation,
features, offsets, user dictionaries, n-best results and concurrent use — so
they run in under a second and need no download.

## Buy me a coffee

Porting this took a while. If it saved you some of yours, a coffee is very
welcome — but the library is free either way, and nothing here is gated.

[![Buy me a coffee](https://img.shields.io/badge/PayPal-Buy%20me%20a%20coffee-00457C?style=for-the-badge&logo=paypal&logoColor=white)](https://www.paypal.com/qrcodes/p2pqrc/7KVTHR9K7H2AU)

## License

Apache License, Version 2.0, the same as upstream Kuromoji. See
[LICENSE.md](LICENSE.md) and [NOTICE.md](NOTICE.md).

The dictionary data is **not** covered by that licence and is not distributed
here. If you redistribute a compiled dictionary, the source dictionary's own
terms apply — see the third-party section of [NOTICE.md](NOTICE.md).
