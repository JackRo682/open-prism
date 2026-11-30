import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { createRequire } from 'node:module';
import React from 'react';
import { renderToStaticMarkup } from 'react-dom/server';
import ts from 'typescript';

const require = createRequire(import.meta.url);

async function loadTsx(path, replacements = {}) {
  const source = await readFile(new URL('../' + path, import.meta.url), 'utf8');
  const result = ts.transpileModule(source, {
    fileName: path,
    compilerOptions: { jsx: ts.JsxEmit.ReactJSX, module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, esModuleInterop: true },
  });
  const module = { exports: {} };
  const resolve = name => Object.hasOwn(replacements, name) ? replacements[name] : require(name);
  new Function('require', 'module', 'exports', result.outputText)(resolve, module, module.exports);
  return module.exports;
}

test('only the anonymous /chat route receives the Kakao treatment', async () => {
  const guest = () => null;
  const workspace = () => null;
  let account = null;
  const { default: page } = await loadTsx('app/[...path]/page.tsx', {
    'next/navigation': {},
    '../workspace': workspace,
    '../../components/guest/guest-workspace': guest,
    '../public-page': { __esModule: true, default: () => null, PublicSharePage: () => null },
    '../chatgpt-auth': {
      getChatGPTUser: async () => account,
      chatGPTSignInPath: path => '/sign-in?next=' + encodeURIComponent(path),
      requireChatGPTUser: async () => { throw new Error('sign-in required'); },
    },
  });
  const route = (segments, query) => page({ params: Promise.resolve({ path: segments }), searchParams: Promise.resolve(query) });
  for (const source of ['kakao', ' Kakao ']) {
    const result = await route(['chat'], { utm_source: source });
    assert.equal(result.type, guest);
    assert.equal(result.props.kakaoEntry, true);
  }
  for (const query of [{}, { utm_source: 'other' }, { utm_source: ['kakao', 'other'] }]) {
    assert.equal((await route(['chat'], query)).props.kakaoEntry, false);
  }
  await assert.rejects(route(['chat', 'saved'], { utm_source: 'kakao' }), /sign-in required/);
  account = { id: 'signed-in-fixture' };
  assert.equal((await route(['chat'], { utm_source: 'kakao' })).type, workspace);
});

test('the model-attributed example is initially folded and never becomes a chat message', async () => {
  const { default: Example, rentalQuestion } = await loadTsx('components/guest/kakao-welcome.tsx');
  const html = renderToStaticMarkup(React.createElement(Example));
  assert.ok(html.includes('GPT-6 Astra가 생성한 답변 예시') && html.includes(rentalQuestion));
  assert.match(html, /<details class="pg-kakao-details"><summary>/);
  assert.ok(html.includes('A가 52만 8천 원'));
  assert.ok(html.includes('B가 평균 2만 2천 원 더 저렴해요.'));
  assert.ok(html.includes('9/17(약 52.94%)'));
  assert.doesNotMatch(html, /<form|<textarea|pg-conversation|pg-assistant/);
});

test('using the example offers an editable draft and leaves existing drafts intact', async () => {
  const { KakaoComposerHeading, rentalQuestion } = await loadTsx('components/guest/kakao-welcome.tsx');
  const drafts = [];
  const heading = hasDraft => KakaoComposerHeading({ hasDraft, onUseQuestion: text => drafts.push(text) });
  const control = element => React.Children.toArray(element.props.children).find(child => child.type === 'button');
  const button = control(heading(false));
  assert.equal(button.props.type, 'button');
  assert.equal(button.props['aria-controls'], 'pg-prompt');
  assert.deepEqual(drafts, []);
  button.props.onClick();
  assert.deepEqual(drafts, [rentalQuestion]);
  assert.equal(control(heading(true)), undefined);
  assert.match(renderToStaticMarkup(heading(true)), /<label for="pg-prompt">무료 모델로 내 질문하기<\/label>/);
});
