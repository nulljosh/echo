// Runs Whisper off the main thread so the page stays smooth. The engine comes from jsDelivr and the model from Hugging
// Face, both pinned, and the browser keeps them for next time. _headers lets only this file reach those two.
import { RATE, lines, stuck } from './transcript.js';

const ENGINE = 'https://cdn.jsdelivr.net/npm/@huggingface/transformers@4.3.2/dist/transformers.min.js';
let engine, loaded, asr;

async function load(model) {
  engine ??= await import(ENGINE);
  const wasm = engine.env.backends.onnx.wasm;
  // The plain build: half the size of the default one, which adds graphics card support this doesn't use.
  const base = `https://cdn.jsdelivr.net/npm/onnxruntime-web@${engine.env.backends.onnx.versions.web}/dist/ort-wasm-simd-threaded`;
  wasm.wasmPaths = { mjs: `${base}.mjs`, wasm: `${base}.wasm` };
  engine.env.allowLocalModels = false;
  if (loaded === model.id) return;
  await asr?.dispose();
  const files = {};
  asr = await engine.pipeline('automatic-speech-recognition', model.id, {
    revision: model.revision, dtype: 'q8', device: 'wasm',
    progress_callback: (p) => {
      if (p.status !== 'progress' || !p.file.endsWith('.onnx')) return;
      files[p.file] = [p.loaded, p.total];
      const [got, all] = Object.values(files).reduce(([a, b], [c, d]) => [a + c, b + d], [0, 0]);
      postMessage({ status: 'loading', got, all });
    },
  });
  loaded = model.id;
}

/** Whisper names the language in its first word if you let it. The library always assumes English, so ask here. */
async function hear(samples) {
  const { start, ids } = { start: asr.model.generation_config.decoder_start_token_id, ids: asr.model.generation_config.lang_to_id };
  const { input_features } = await asr.processor(samples);
  const { logits } = await asr.model({ input_features, decoder_input_ids: new engine.Tensor('int64', [BigInt(start)], [1, 1]) });
  const best = Object.entries(ids).reduce((a, b) => (logits.data[b[1]] > logits.data[a[1]] ? b : a));
  return best[0].slice(2, -2); // <|en|>
}

onmessage = async ({ data: { samples, cut, language, model } }) => {
  try {
    postMessage({ status: 'loading' });
    await load(model);
    const lang = language === 'auto' ? await hear(samples.subarray(...cut[0])) : language;
    const said = [];
    for (const [from, to] of cut) {
      postMessage({ status: 'writing', share: from / samples.length, said, language: lang });
      const piece = samples.subarray(from, to), how = { language: lang, task: 'transcribe', return_timestamps: true };
      let heard = await asr(piece, how);
      // Stuck on one phrase: write this piece again, never letting the same four tokens come twice.
      if (stuck(heard.text)) heard = await asr(piece, { ...how, no_repeat_ngram_size: 4 });
      said.push(...lines(heard.chunks, from / RATE, (to - from) / RATE));
    }
    postMessage({ done: true, said, language: lang });
  } catch (e) { postMessage({ error: String(e?.message ?? e) }); }
};
