# cohere-metal (vendored)

The engine that runs Cohere Transcribe Large on the GPU, copied from [BradleyFarquharson/cohere-metal](https://github.com/BradleyFarquharson/cohere-metal) at revision `e8a8b61ca488640c66d04c664d37a75c54b098fd` (MIT, see [LICENSE](LICENSE)).

It is a copy and not a package dependency for one reason: SwiftPM's native build system looks for the shader files next to `Contents` in the app, where code signing does not allow any. A released app would crash as soon as the model loads.

Differences from the original:

- `KernelFiles.swift` is new and finds the shaders in the app's `Resources`. `GPU.swift` and `AlignmentHeads.swift` ask it instead of `Bundle.module`.
- `Engine+FirstChunk.swift` is new and tells where the engine will cut a recording that is still growing.
- Only the files this engine needs are here. The command line tool, server, compact models, probes, benchmarks and tests are left out.

To update, copy the same files from a newer revision, apply the first two points again, change the revision above, and compare `DictateBench --large` on real recordings with the previous version.
