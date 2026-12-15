// Gera lib/src/web/ui/styles.g.dart a partir do CSS do VLibras original.
//
// Usa o mesmo Tailwind v4 + daisyUI do original (instalados na raiz do
// repositório com `pnpm install`), mas varre as fontes Dart do pacote em
// vez dos .tsx. Aplica o mesmo pós-processamento de
// src/common/utils/dom.ts (`:root` -> `:host`, rem -> px, `@property` para
// o documento) e achata os CSS aninhados de captura e modo expandido.
//
// Uso (a partir de dart/vlibras): node tool/css/build_css.mjs

import { createRequire } from "node:module";
import { readFileSync, writeFileSync, readdirSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const pkg = resolve(here, "..", "..");
const repo = resolve(pkg, "..", "..");
const pnpm = join(repo, "node_modules", ".pnpm");

function pnpmDir(prefix, name) {
	const entry = readdirSync(pnpm).find((d) => d.startsWith(prefix));
	if (!entry) throw new Error(`pacote não encontrado em node_modules/.pnpm: ${prefix} (rode pnpm install na raiz)`);
	return join(pnpm, entry, "node_modules", name);
}

const require = createRequire(import.meta.url);
const tailwindNode = await import(pathToFileURL(join(pnpmDir("@tailwindcss+node@", "@tailwindcss/node"), "dist", "index.mjs")).href);
const { Scanner } = require(pnpmDir("@tailwindcss+oxide@", "@tailwindcss/oxide"));
const lightning = require(pnpmDir("lightningcss@", "lightningcss"));

const stylesDir = join(repo, "src", "common", "styles");
const dartLib = join(pkg, "lib").replaceAll("\\", "/");

// global.css do original, trocando a varredura dos .tsx pelas fontes Dart.
const global = readFileSync(join(stylesDir, "global.css"), "utf8").replace(
	/@import\s+"tailwindcss";/,
	`@import "tailwindcss" source(none);\n@source "${dartLib}/**/*.dart";\n@source not "${dartLib}/src/web/ui/styles.g.dart";`,
);

const compiler = await tailwindNode.compile(global, {
	base: stylesDir,
	from: join(stylesDir, "global.css"),
	onDependency: () => {},
});

const sources = compiler.sources.map((s) => ({ base: s.base, pattern: s.pattern, negated: s.negated }));
const scanner = new Scanner({ sources });
const candidates = scanner.scan();
let css = compiler.build(candidates);

const targets = { chrome: 111 << 16, firefox: 128 << 16, safari: (16 << 16) | (4 << 8) };

function flatten(code, filename) {
	return lightning
		.transform({ filename, code: Buffer.from(code), minify: true, targets, drafts: { customMedia: true } })
		.code.toString();
}

const REM_TO_PX = 16;
const remToPx = (s) => s.replace(/(-?(?:\d+\.?\d*|\.\d+))rem\b/g, (_, v) => `${Number.parseFloat(v) * REM_TO_PX}px`);

css = flatten(css, "global.css");
css = remToPx(css.replace(/:root/g, ":host"));

const propertyRules = [];
const shadowCss = css.replace(/@property\s+[^{]+\{[^}]*\}/g, (m) => {
	propertyRules.push(m);
	return "";
});

const widgetDir = join(repo, "src", "widget", "styles");
const textCapture = flatten(readFileSync(join(widgetDir, "text-capture.css"), "utf8"), "text-capture.css");
const expanded = flatten(readFileSync(join(widgetDir, "expanded-mode.css"), "utf8"), "expanded-mode.css");
const documentCss = [propertyRules.join("\n"), textCapture, expanded].join("\n");

// Literal Dart cru (r'''...''') não aceita a sequência de três aspas.
const dartString = (s) => {
	if (s.includes("'''")) throw new Error("CSS contém ''' e não cabe num literal cru");
	return `r'''${s}'''`;
};

const out = `// GERADO por tool/css/build_css.mjs a partir do CSS do VLibras original
// (Tailwind v4 + daisyUI). Não edite à mão; rode o gerador de novo.
// ignore_for_file: lines_longer_than_80_chars

/// CSS do shadow DOM do painel.
const widgetCss = ${dartString(shadowCss)};

/// CSS aplicado ao documento: regras \`@property\` (não funcionam dentro do
/// shadow DOM), sublinhado da captura de texto e trava de rolagem do modo
/// expandido. Removido no \`dispose\`.
const documentCss = ${dartString(documentCss)};
`;

writeFileSync(join(pkg, "lib", "src", "web", "ui", "styles.g.dart"), out);
console.log(
	`styles.g.dart: ${candidates.length} candidatos, widget ${shadowCss.length} bytes, documento ${documentCss.length} bytes`,
);
