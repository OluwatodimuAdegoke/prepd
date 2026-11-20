// The one place that talks to Gemini. Everything else passes in files and
// a JSON schema and gets plain objects back, so the provider can change
// without touching the readers.
import { GoogleGenAI } from '@google/genai';

/** Gemini's limit for files sent inside one request is about 20 MB. */
export const MAX_INLINE_BYTES = 14 * 1024 * 1024;

export class AiBusyError extends Error {
  constructor(message = 'The AI is busy right now. Try again in a minute.') {
    super(message);
    this.name = 'AiBusyError';
  }
}

/**
 * Sends [files] (Buffers with a mimeType) and [prompt] in one request and
 * returns the JSON the model wrote, shaped by [schema].
 *
 * @param {object} p
 * @param {string} p.apiKey
 * @param {string} p.model
 * @param {string} p.system   standing instructions
 * @param {string} p.prompt   this request's text
 * @param {{data: Buffer, mimeType: string}[]} p.files
 * @param {object} p.schema   JSON schema for the reply
 * @param {(req: object) => Promise<{text?: string}>} [p.generate] for tests
 */
export async function askForJson({ apiKey, model, system, prompt, files, schema, generate }) {
  const total = files.reduce((n, f) => n + f.data.length, 0);
  if (total > MAX_INLINE_BYTES) throw new Error('Those files are too big to read in one go.');

  const request = {
    model,
    contents: [
      {
        role: 'user',
        parts: [
          ...files.map((f) => ({ inlineData: { mimeType: f.mimeType, data: f.data.toString('base64') } })),
          { text: prompt },
        ],
      },
    ],
    config: {
      systemInstruction: system,
      responseMimeType: 'application/json',
      responseJsonSchema: schema,
      temperature: 0.2,
    },
  };

  const send = generate ?? ((req) => new GoogleGenAI({ apiKey }).models.generateContent(req));
  let res;
  try {
    res = await send(request);
  } catch (err) {
    const status = err?.status ?? err?.code;
    // 429: the free tier's per-minute or daily limit. 503: overloaded.
    if (status === 429 || status === 503 || /RESOURCE_EXHAUSTED|UNAVAILABLE/.test(String(err?.message))) {
      throw new AiBusyError();
    }
    throw err;
  }
  const text = res?.text;
  if (!text) throw new Error('The AI returned nothing.');
  try {
    return JSON.parse(text);
  } catch {
    throw new Error('The AI returned something unreadable.');
  }
}
