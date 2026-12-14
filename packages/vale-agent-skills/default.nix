{
  lib,
  stdenvNoCC,
  fetchurl,
  runCommand,
  makeWrapper,
  spdx-license-list-data,
  nodejs,
  bash,
  gitMinimal,
  vale,
}:
let
  # Use the same upstream revision for the engine, its house mechanics and its
  # generated Vale rules. The web upload only needs the portable JS files.
  rev = "439a24332ad4769c48d27a7c133d1b221b38d493"; # v3.41.0
  archive = fetchurl {
    url = "https://codeload.github.com/conorbronsdon/avoid-ai-writing/tar.gz/${rev}";
    hash = "sha256-r2dmPqH3JmCcaYCyEJUZcojrJx8Y4izOwdCBd7+t9u8=";
  };
  upstream = runCommand "avoid-ai-writing-source-3.41.0" { } ''
    mkdir $out
    tar xf ${archive} --strip-components=1 -C $out
    # Test the same parser, detector and house-checker code that both CLIs ship.
    patch -d $out/scripts -p1 < ${./markdown-code-spans.patch}
    patch -d $out -p1 < ${./report-locations.patch}
    patch -d $out -p1 < ${./detector-scaling.patch}
  '';
  # The standalone bundle works offline in both Node and the web upload.
  commonmark = fetchurl {
    url = "https://registry.npmjs.org/commonmark/-/commonmark-0.31.2.tgz";
    hash = "sha256-2jtA61oGgktGGO1aKWS+w/TmqV/T3ZBHFfkpPHd4KPE=";
  };
  portable = runCommand "lint-prose-portable" { } ''
    mkdir $out
    cp ${./lint-prose.js} $out/lint-prose.js
    cp ${upstream}/detector/patterns.js ${upstream}/LICENSE $out/
    tar xOf ${commonmark} package/dist/commonmark.js > $out/commonmark.js
    tar xOf ${commonmark} package/LICENSE > $out/LICENSE.commonmark
    cat ${./commonmark-dependency-notices.txt} >> $out/LICENSE.commonmark
    cp ${upstream}/scripts/{check-style,markdown-prose,html-entity-names}.js $out/
  '';
in
stdenvNoCC.mkDerivation {
  pname = "lint-prose";
  version = "1.0.0";
  src = ./.;
  nativeBuildInputs = [ makeWrapper ];
  dontBuild = true;
  installPhase = ''
    share=$out/share/lint-prose
    mkdir -p $out/bin $share
    cp -R configs styles ${portable}/. $share/
    cp -R ${upstream}/vale/AvoidAIWriting $share/styles/
    cp ${../../ATTRIBUTION.md} $share/ATTRIBUTION.md
    cp ${spdx-license-list-data.text}/text/CC-BY-SA-4.0.txt $share/styles/Diataxis/LICENSE
    makeWrapper ${nodejs}/bin/node $out/bin/lint-prose \
      --add-flags "$share/lint-prose.js" --prefix PATH : ${lib.makeBinPath [ vale ]} \
      --set VALE_STYLES_PATH $share/styles
  '';
  doInstallCheck = true;
  nativeInstallCheckInputs = [
    nodejs
    vale
    gitMinimal
    bash
  ];
  installCheckPhase = ''
    export PATH=$out/bin:$PATH HOME=$TMPDIR
    export VALE_STYLES_PATH=$out/share/lint-prose/styles
    grep -Fq 'Daniele Procida' $out/share/lint-prose/ATTRIBUTION.md
    grep -Fq 'Attribution-ShareAlike 4.0 International' "$VALE_STYLES_PATH/Diataxis/LICENSE"
    ${bash}/bin/bash tests/run-tests.sh
    node tests/suite.test.js
    node ${upstream}/detector/patterns.test.js
    node ${upstream}/detector/categories.test.js
    node ${upstream}/scripts/check-style.test.js
  '';
  passthru = { inherit portable; };
  meta = {
    mainProgram = "lint-prose";
    inherit (vale.meta) platforms;
    license = [
      lib.licenses.mit
      lib.licenses.bsd2
      lib.licenses.cc-by-sa-40
    ];
  };
}
