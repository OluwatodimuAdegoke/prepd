// Syllabus → course details, class times, grade weights and dated items.
// One AI request per syllabus. cleanSyllabus() checks whatever comes back
// so the app only ever sees well-formed values.

export const ITEM_TYPES = ['exam', 'quiz', 'assignment', 'project', 'reading', 'task'];

export const SYLLABUS_SCHEMA = {
  type: 'object',
  properties: {
    code: { type: 'string', description: 'Course code, e.g. "PHY 201". Empty if none.' },
    name: { type: 'string', description: 'Course title, e.g. "Electricity and Magnetism".' },
    instructor: { type: 'string' },
    section: { type: 'string' },
    meetings: {
      type: 'array',
      description: 'Weekly class meetings (lectures, labs, recitations).',
      items: {
        type: 'object',
        properties: {
          weekday: { type: 'integer', description: '1 = Monday … 7 = Sunday' },
          start: { type: 'string', description: '24-hour "HH:MM"' },
          end: { type: 'string', description: '24-hour "HH:MM"' },
          room: { type: 'string' },
        },
        required: ['weekday', 'start', 'end'],
      },
    },
    weights: {
      type: 'array',
      description: 'Grade breakdown.',
      items: {
        type: 'object',
        properties: { label: { type: 'string' }, percent: { type: 'number' } },
        required: ['label', 'percent'],
      },
    },
    items: {
      type: 'array',
      description: 'Every dated or due thing: exams, quizzes, assignments, projects, readings.',
      items: {
        type: 'object',
        properties: {
          type: { type: 'string', enum: ITEM_TYPES },
          title: { type: 'string' },
          date: { type: 'string', description: '"YYYY-MM-DD", or "" if the syllabus gives no date' },
          time: { type: 'string', description: '24-hour "HH:MM" due or start time, or ""' },
          endTime: { type: 'string', description: 'For exams: "HH:MM" end time, or ""' },
          room: { type: 'string' },
          weight: { type: 'number', description: 'Percent of the final grade, or 0 if not stated' },
          page: { type: 'integer', description: 'Page (or photo) number it was found on, from 1' },
          unsure: { type: 'boolean', description: 'True when the date or details had to be guessed' },
        },
        required: ['type', 'title', 'date'],
      },
    },
  },
  required: ['code', 'name', 'meetings', 'weights', 'items'],
};

export const SYLLABUS_SYSTEM = `You read course syllabi for a student planner app.
Extract only what the syllabus says. Do not invent items, dates, rooms or weights.
- Dates: resolve to real calendar dates. When the syllabus gives "Week 5" or a weekday,
  work it out from the term dates you're given. If you can't, leave date "" and set unsure.
- Set unsure to true whenever a date, time or weight is a guess or reads ambiguously.
- One entry per item: "Homework 1" … "Homework 10" are ten items when each has a date.
- Weekly classes go in meetings, not items. Holidays and breaks are not items.
- Times are 24-hour HH:MM in the course's local time.`;

const HHMM = /^([01]?\d|2[0-3]):([0-5]\d)$/;
const DATE = /^(\d{4})-(\d{2})-(\d{2})$/;

const str = (v, max = 200) => (typeof v === 'string' ? v.trim().slice(0, max) : '');
const minutes = (v) => {
  const m = HHMM.exec(str(v));
  return m ? Number(m[1]) * 60 + Number(m[2]) : null;
};
const validDate = (v) => {
  const m = DATE.exec(str(v));
  if (!m) return '';
  const d = new Date(Date.UTC(+m[1], +m[2] - 1, +m[3]));
  return d.getUTCMonth() === +m[2] - 1 && d.getUTCDate() === +m[3] ? str(v) : '';
};
const percent = (v) =>
  typeof v === 'number' && Number.isFinite(v) && v > 0 && v <= 100 ? Math.round(v * 10) / 10 : null;

/** Checks and tidies what the model returned. Never throws on bad fields. */
export function cleanSyllabus(raw) {
  const r = raw && typeof raw === 'object' ? raw : {};
  const meetings = (Array.isArray(r.meetings) ? r.meetings : [])
    .map((m) => ({
      weekday: Math.trunc(Number(m?.weekday)),
      start: minutes(m?.start),
      end: minutes(m?.end),
      room: str(m?.room, 60),
    }))
    .filter((m) => m.weekday >= 1 && m.weekday <= 7 && m.start != null && m.end != null && m.end > m.start)
    .slice(0, 14);

  const weights = (Array.isArray(r.weights) ? r.weights : [])
    .map((w) => ({ label: str(w?.label, 60), percent: percent(w?.percent) }))
    .filter((w) => w.label && w.percent != null)
    .slice(0, 20);

  const items = (Array.isArray(r.items) ? r.items : [])
    .map((it) => {
      const date = validDate(it?.date);
      const time = minutes(it?.time);
      const end = minutes(it?.endTime);
      return {
        type: ITEM_TYPES.includes(it?.type) ? it.type : 'task',
        title: str(it?.title, 120),
        date,
        time,
        endTime: end != null && time != null && end > time ? end : null,
        room: str(it?.room, 60),
        weight: percent(it?.weight),
        page: Math.max(0, Math.trunc(Number(it?.page) || 0)),
        unsure: it?.unsure === true || !date,
      };
    })
    .filter((it) => it.title)
    .slice(0, 200);

  return {
    code: str(r.code, 20),
    name: str(r.name, 120),
    instructor: str(r.instructor, 80),
    section: str(r.section, 40),
    meetings,
    weights,
    items,
  };
}

/** The request text: what we know about the term, so dates can be resolved. */
export function syllabusPrompt({ termName, termStart, termEnd, today, isPdf }) {
  const lines = [
    isPdf ? 'This is the syllabus as a PDF.' : 'These photos are the syllabus pages, in order.',
    `Today is ${today}.`,
  ];
  if (termStart && termEnd) {
    lines.push(`The term${termName ? ` (${termName})` : ''} runs ${termStart} to ${termEnd}. Week 1 starts ${termStart}.`);
  }
  lines.push('Extract the course details, weekly meetings, grade weights and every dated item.');
  return lines.join('\n');
}
