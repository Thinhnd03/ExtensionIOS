// Bundled by tools/rubik/export.py with the website's esbuild: reads the website's Rubik 3×3 data and texts and writes
// them as JSON for the app (Extension/Features/Rubik/Cube3/Methods/). Run it after the website's Rubik data changes.
import * as fs from 'fs';
import * as path from 'path';
import { METHODS } from '@web/extensions/rubik/3x3/compare/compare-data';
import { CUBE3_TEXTS } from '@web/extensions/rubik/3x3/cube3.i18n';
import { GEO, RIM } from '@web/extensions/rubik/3x3/cube3-geometry';
import { EDGES, EO, SEED, TURNS } from '@web/extensions/rubik/3x3/zz/eoline/eoline-data';
import { EO_TEXTS } from '@web/extensions/rubik/3x3/zz/eoline/eoline.i18n';
import * as cfop from '@web/extensions/rubik/3x3/cfop/cfop.i18n';
import * as zb from '@web/extensions/rubik/3x3/zb/zb.i18n';
import * as leor from '@web/extensions/rubik/3x3/leor/leor.i18n';
import * as mehta from '@web/extensions/rubik/3x3/mehta/mehta.i18n';
import * as zz from '@web/extensions/rubik/3x3/zz/zz.i18n';
import * as cfce from '@web/extensions/rubik/3x3/cfce/cfce.i18n';
import * as roux from '@web/extensions/rubik/3x3/roux/roux.i18n';
import * as petrus from '@web/extensions/rubik/3x3/petrus/petrus.i18n';
import * as lbl from '@web/extensions/rubik/3x3/lbl/lbl.i18n';

const OUT = process.argv[2];
const LANGS = ['vi', 'en', 'zh'] as const;
const MENUS: Record<string, any> = { cfop, zb, leor, mehta, zz, cfce, roux, petrus, lbl };

/** The website's bits of HTML in texts, as markdown for SwiftUI's Text. */
const md = (html: string) =>
  html.replace(/<\/?(b|strong)>/g, '**').replace(/<br\s*\/?>/g, '\n').replace(/<[^>]+>/g, '').replace(/&nbsp;/g, ' ');

const menuOf = (id: string) => Object.values(MENUS[id.toLowerCase()]).find((v: any) => v?.vi?.parts) as any;
const write = (file: string, value: unknown) => {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, JSON.stringify(value));
};

const methods = [];
for (const m of METHODS) {
  const menu = menuOf(m.id);
  const card = (lang: string) => CUBE3_TEXTS[lang as 'vi'].parts.find((p) => p.path === m.id.toLowerCase())!;
  if (menu.vi.parts.length !== m.steps.length) throw new Error(`${m.id}: ${menu.vi.parts.length} parts, ${m.steps.length} steps`);
  const steps = m.steps.map((s, k) => {
    const file = `${m.id}-${s.id}`;
    const view = s.step.view && s.step.view !== GEO ? s.step.view : undefined;
    const texts = Object.fromEntries(LANGS.map((l) => {
      const t = s.texts[l];
      return [l, {
        title: t.title, lead: md(t.lead), guide: t.guide.map(md), caseOption: t.caseOption, name: t.name,
        done: t.done, catalogLead: md(t.catalogLead), all: t.all, labels: t.labels, groups: t.groups,
        descs: t.descs, names: t.names, dones: t.dones ?? {},
      }];
    }));
    const extra = m.id === 'ZZ' && s.id === 'EOLine'
      ? { eo: { edges: EDGES, table: EO, seed: SEED, turns: TURNS, texts: Object.fromEntries(LANGS.map((l) => [l, EO_TEXTS[l]])) } }
      : {};
    write(path.join(OUT, m.id, file + '.json'), {
      top: s.step.top, view, sticker: s.step.stickers, cases: s.step.cases, texts, ...extra,
    });
    return {
      id: s.id, file, count: s.step.cases.length,
      title: Object.fromEntries(LANGS.map((l) => [l, menuOf(m.id)[l].parts[k].title])),
      text: Object.fromEntries(LANGS.map((l) => [l, menuOf(m.id)[l].parts[k].text])),
      goal: s.goal,
    };
  });
  methods.push({
    id: m.id,
    title: Object.fromEntries(LANGS.map((l) => [l, card(l).title])),
    level: Object.fromEntries(LANGS.map((l) => [l, card(l).level])),
    summary: Object.fromEntries(LANGS.map((l) => [l, card(l).text])),
    lead: Object.fromEntries(LANGS.map((l) => [l, md(menu[l].lead)])),
    steps,
  });
}
// the website's order on the 3×3 page (CFOP first)
const order = CUBE3_TEXTS.vi.parts.map((p) => p.path);
methods.sort((a, b) => order.indexOf(a.id.toLowerCase()) - order.indexOf(b.id.toLowerCase()));
write(path.join(OUT, 'Methods.json'), { rim: RIM, methods });
console.log(methods.map((m) => `${m.id}: ${m.steps.map((s: any) => s.id + ' ' + s.count).join(', ')}`).join('\n'));
