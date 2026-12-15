# Exemplo

`web/main.dart` monta o widget com exclusão por classe (`vlibras-ignore`),
por seletor (`[data-sigiloso]`, `.cpf`), por predicado (tudo dentro de
`<form>`) e um `beforeTranslate` que mascara CPF. Os eventos aparecem na
página.

```sh
cd dart/vlibras
dart compile js -O2 -o example/web/main.dart.js example/web/main.dart
# sirva example/web por HTTP, por exemplo:
dart pub global run dhttpd --path example/web
```

Para usar uma cópia local dos assets (inclusive o player), gere-os com
`dart run tool/build_assets.dart --out example/web/vlibras` e abra
`index.html?assets=vlibras/`.
