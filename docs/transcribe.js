// Speech to text in the browser. The file is read here and handed to transcribe-worker.js, which runs Whisper on this
// computer. Nothing in this file, or that one, sends audio or text anywhere.
import { RATE, pieces } from './transcript.js';

export const MODELS = {
  quick: { id: 'onnx-community/whisper-tiny', revision: 'ff4177021cc41f7db950912b73ea4fdf7d01d8e7' },
  better: { id: 'onnx-community/whisper-base', revision: '27a07b4b52b3a4c5886134bb4320e93e1a4bbc7c' },
};

/** Any sound the browser can play, video included, as one channel at the model's rate. */
async function decode(file) {
  const audio = await new OfflineAudioContext(1, 1, RATE).decodeAudioData(await file.arrayBuffer());
  const mono = audio.getChannelData(0).slice();
  for (let c = 1; c < audio.numberOfChannels; c++) audio.getChannelData(c).forEach((v, i) => { mono[i] += v; });
  if (audio.numberOfChannels > 1) for (let i = 0; i < mono.length; i++) mono[i] /= audio.numberOfChannels;
  return mono;
}

let worker;
export function stop() { worker?.terminate(); worker = null; }

/** Resolves to [{start, end, text}] in seconds. `on` hears {status, share, said} as it goes. */
export async function transcribe(file, { language = 'auto', model = 'better', on = () => {} } = {}) {
  on({ status: 'reading' });
  let samples;
  try { samples = await decode(file); } catch { throw new Error('unreadable'); }
  const cut = pieces(samples);
  if (!cut.length) throw new Error('silent');
  worker ??= new Worker(new URL('transcribe-worker.js', import.meta.url), { type: 'module' });
  const mine = worker;
  return new Promise((resolve, reject) => {
    mine.onerror = () => { stop(); reject(new Error('engine')); };
    mine.onmessage = ({ data }) => {
      if (data.error) { stop(); reject(new Error('engine', { cause: data.error })); }
      else if (data.done) resolve(data.said);
      else on(data);
    };
    mine.postMessage({ samples, cut, language, model: MODELS[model] }, [samples.buffer]);
  });
}
