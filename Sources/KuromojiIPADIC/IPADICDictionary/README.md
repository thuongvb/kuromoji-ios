# IPADIC dictionary resources

This directory holds the compiled IPADIC binary dictionary. It ships empty
because the dictionary is ~50 MB and is built from the MeCab IPADIC sources,
which carry their own licence (see `NOTICE.md` at the repository root).

Populate it with:

```bash
./scripts/build-ipadic.sh
```

That downloads `mecab-ipadic-2.7.0-20070801`, compiles it with the
`kuromoji-build` tool and writes these files here:

- `fst.bin`
- `connectionCosts.bin`
- `characterDefinitions.bin`
- `unknownDictionary.bin`
- `tokenInfoDictionary.bin`
- `tokenInfoFeaturesMap.bin`
- `tokenInfoPartOfSpeechMap.bin`
- `tokenInfoTargetMap.bin`

The directory is deliberately not called `Resources`: a folder by that name
inside a shallow iOS resource bundle makes `codesign` reject the bundle.

If you would rather not embed the dictionary in your app binary, leave this
directory empty and point the tokenizer at a directory you download at runtime:

```swift
let tokenizer = try IPADICTokenizer(dictionary: .directory(downloadedDictionaryURL))
```
