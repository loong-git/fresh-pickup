#!/usr/bin/env python3
"""Generate local, static, responsive legal draft pages from canonical Markdown and versions.json."""
import argparse
from html import escape
import json
from pathlib import Path
import re
import shutil

SOURCE = Path(__file__).resolve().parent
APP = SOURCE.parents[1]
DEFAULT_OUT = APP / 'appstore' / 'legal-site'


def inline(text):
    escaped = escape(text, quote=False)
    escaped = re.sub(r'`([^`]+)`', r'<code>\1</code>', escaped)
    escaped = re.sub(r'\*\*(.+?)\*\*', r'<strong>\1</strong>', escaped)
    escaped = re.sub(r'(?<!\*)\*([^*]+)\*(?!\*)', r'<em>\1</em>', escaped)
    escaped = re.sub(r'(https://[A-Za-z0-9./_?&=%#:+-]+)', r'<a href="\1" rel="noopener noreferrer">\1</a>', escaped)
    escaped = re.sub(r'(【待确认：[^】]+】)', r'<span class="pending">\1</span>', escaped)
    return escaped


def cells(line):
    return [cell.strip() for cell in line.strip().strip('|').split('|')]


def markdown_to_html(markdown):
    lines = markdown.splitlines()
    output, paragraph, list_kind, table_rows = [], [], None, []

    def flush_paragraph():
        nonlocal paragraph
        if paragraph:
            output.append('<p>' + inline(' '.join(x.strip() for x in paragraph)) + '</p>')
            paragraph = []

    def flush_list():
        nonlocal list_kind
        if list_kind:
            output.append(f'</{list_kind}>')
            list_kind = None

    def flush_table():
        nonlocal table_rows
        if not table_rows:
            return
        header = table_rows[0]
        body = table_rows[1:]
        output.append('<div class="table-wrap"><table><thead><tr>' + ''.join('<th scope="col">'+inline(x)+'</th>' for x in header) + '</tr></thead><tbody>')
        for row in body:
            output.append('<tr>' + ''.join('<td>'+inline(x)+'</td>' for x in row) + '</tr>')
        output.append('</tbody></table></div>')
        table_rows = []

    index = 0
    skipped_title = False
    while index < len(lines):
        line = lines[index]
        stripped = line.strip()
        if not stripped:
            flush_paragraph(); flush_list(); flush_table(); index += 1; continue
        if stripped.startswith('|'):
            flush_paragraph(); flush_list()
            row = cells(stripped)
            if row and all(re.fullmatch(r':?-{3,}:?', value.replace(' ', '')) for value in row):
                index += 1; continue
            table_rows.append(row); index += 1; continue
        flush_table()
        heading = re.match(r'^(#{1,6})\s+(.+)$', stripped)
        if heading:
            flush_paragraph(); flush_list()
            depth = len(heading.group(1))
            if depth != 1 or skipped_title:
                output.append(f'<h{depth}>'+inline(heading.group(2))+f'</h{depth}>')
            skipped_title = True
            index += 1; continue
        ordered = re.match(r'^\d+\.\s+(.+)$', stripped)
        unordered = re.match(r'^[-*]\s+(.+)$', stripped)
        if ordered or unordered:
            flush_paragraph()
            kind = 'ol' if ordered else 'ul'
            if list_kind != kind:
                flush_list(); output.append(f'<{kind}>'); list_kind = kind
            output.append('<li>'+inline((ordered or unordered).group(1))+'</li>')
            index += 1; continue
        flush_list()
        paragraph.append(stripped)
        index += 1
    flush_paragraph(); flush_list(); flush_table()
    return '\n'.join(output)


def shown(value, fallback='待确认'):
    return escape(value.strip()) if isinstance(value, str) and value.strip() else fallback


def page(title, file_name, markdown, legal, site_config):
    operator = legal['operator']
    status_label = '主体待核实，法律文本待确认；不得作为正式生效版本发布。'
    body = markdown_to_html(markdown)
    revision_key = 'privacyDraftRevision' if file_name == 'privacy.html' else 'termsDraftRevision'
    version_key = 'privacyPolicyVersion' if file_name == 'privacy.html' else 'userTermsVersion'
    nav_privacy = 'aria-current="page"' if file_name == 'privacy.html' else ''
    nav_terms = 'aria-current="page"' if file_name == 'terms.html' else ''
    return f'''<!doctype html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
  <meta name="color-scheme" content="light">
  <meta name="theme-color" content="#12304a">
  <meta name="robots" content="noindex, nofollow">
  <title>{escape(title)} - 快兔骑手（待确认草稿）</title>
  <link rel="icon" type="image/png" href="brand.png">
  <link rel="stylesheet" href="legal.css">
</head>
<body>
  <header class="site-header">
    <a class="brand" href="privacy.html" aria-label="快兔骑手法律文档">
      <img src="brand.png" width="42" height="42" alt="">
      <span>快兔骑手</span>
    </a>
    <nav aria-label="法律文档">
      <a href="privacy.html" {nav_privacy}>隐私政策</a>
      <a href="terms.html" {nav_terms}>用户协议</a>
    </nav>
  </header>
  <main>
    <div class="draft-banner" role="status">
      <strong>待确认草稿</strong>
      <span>{escape(status_label)}</span>
    </div>
    <article>
      <div class="document-meta">
        <p class="eyebrow">快兔骑手 · 法律文件</p>
        <h1>{escape(title)}</h1>
        <p class="revision">草稿修订：{shown(legal.get(revision_key,''))} · 正式版本：{shown(legal.get(version_key,''))}</p>
      </div>
      <section class="party-panel" aria-labelledby="party-title">
        <h2 id="party-title">运营主体信息（待核实）</h2>
        <dl>
          <div><dt>拟用主体</dt><dd>{shown(operator.get('legalName',''))}（{shown(operator.get('organizationType',''))}）</dd></div>
          <div><dt>登记地址</dt><dd>{shown(operator.get('registrationAddress',''), '待补充营业执照注册地址')}</dd></div>
          <div><dt>联系地址</dt><dd>{shown(operator.get('serviceAddress',''), '待补充营业执照注册地址')}</dd></div>
          <div><dt>隐私联系</dt><dd>{shown(operator.get('privacyContactName',''))} {shown(operator.get('privacyPhone',''))} {shown(operator.get('privacyEmail',''))}</dd></div>
          <div><dt>服务联系</dt><dd>{shown(operator.get('supportPhone',''))} {shown(operator.get('supportEmail',''))}</dd></div>
          <div><dt>生效日期</dt><dd>{shown(legal.get('effectiveDate',''))}</dd></div>
        </dl>
      </section>
      <div class="document-body">{body}</div>
    </article>
  </main>
  <footer>
    <span>快兔骑手 · 法律文档草稿</span>
    <span>主体状态：{escape(operator.get('status','pending'))}</span>
    <span>尚未发布为正式政策或协议</span>
  </footer>
</body>
</html>
'''


def build(output=DEFAULT_OUT):
    config = json.loads((SOURCE / 'versions.json').read_text(encoding='utf-8'))
    if output.exists():
        raise FileExistsError(f'Refusing to overwrite existing legal site: {output}')
    output.mkdir(parents=True)
    output.joinpath('privacy.html').write_text(page(
        '快兔骑手 App 隐私政策', 'privacy.html',
        (SOURCE / 'privacy-policy.draft.md').read_text(encoding='utf-8'), config, config), encoding='utf-8')
    output.joinpath('terms.html').write_text(page(
        '快兔骑手 App 用户服务协议', 'terms.html',
        (SOURCE / 'user-terms.draft.md').read_text(encoding='utf-8'), config, config), encoding='utf-8')
    output.joinpath('legal.css').write_text((SOURCE / 'legal.css').read_text(encoding='utf-8'), encoding='utf-8')
    output.joinpath('publication-data.json').write_text(json.dumps({
        'status': config['status'],
        'draftOnly': True,
        'operator': config['operator'],
        'versions': {key: config[key] for key in ['privacyDraftRevision','termsDraftRevision','privacyPolicyVersion','userTermsVersion','legalDocumentVersion','effectiveDate']},
        'urls': {'privacyPolicyUrl': config['privacyPolicyUrl'], 'userTermsUrl': config['userTermsUrl']},
        'futureCompanyTransition': config['futureCompanyTransition'],
    }, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    shutil.copyfile(APP / 'assets/images/kuaintu-rider-logo.png', output / 'brand.png')
    return output


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out', type=Path, default=DEFAULT_OUT)
    args = parser.parse_args()
    result = build(args.out.expanduser().resolve())
    print('Static draft site generated:', result)
