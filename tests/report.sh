#!/usr/bin/env bash
# Gera site/index.html (página estática) a partir de out/. Roda no CI depois do smoke.
set -u
cd "$(dirname "$0")/.." && mkdir -p site
esc() { sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g'; }
REPO="${GITHUB_REPOSITORY:-LucasPaton/lab-containerlab-redes}"
SRV="${GITHUB_SERVER_URL:-https://github.com}"
RUN="$SRV/$REPO/actions/runs/${GITHUB_RUN_ID:-0}"
SHA="${GITHUB_SHA:-local}"
CLAB="$(containerlab version 2>/dev/null | sed -nE 's/^ *version: *//p' | head -1)"
m() { awk -F'\t' -v k="$1" '$1==k {print $2}' out/metrics.tsv 2>/dev/null | head -1 | br; }
# Número no formato brasileiro: 18507.3 -> 18.507,3
br() { awk '{ n=$1; if (n !~ /^[0-9]+(\.[0-9]+)?$/) { print; next }
  split(n, p, "."); i=p[1]; s=""; while (length(i) > 3) { s="." substr(i, length(i)-2) s; i=substr(i, 1, length(i)-3) }
  print i s (p[2] != "" ? "," p[2] : "") }'; }
TOTAL=$(grep -c . out/results.tsv 2>/dev/null); TOTAL=${TOTAL:-0}
OK=$(grep -c $'\tPASS\t' out/results.tsv 2>/dev/null); OK=${OK:-0}
if [ "$TOTAL" -gt 0 ] && [ "$OK" -eq "$TOTAL" ]; then STATUS=ok; LABEL="Todos os testes passaram"
else STATUS=fail; LABEL="Há testes com falha"; fi

card() { printf '<div class="card"><span class="k">%s</span><span class="v">%s</span><span class="u">%s</span></div>\n' "$1" "${2:--}" "$3"; }
raw() {
  printf '<details%s><summary>%s</summary><pre>' "${3:-}" "$1"
  if [ -s "$2" ]; then esc < "$2"; else printf '(sem saída)'; fi
  printf '</pre></details>\n'
}

{
cat <<HTML
<!DOCTYPE html>
<html lang="pt-BR"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Lab de redes com Containerlab · resultados</title>
<meta name="description" content="Resultado da última execução do laboratório de redes: roteamento, NAT, desempenho e simulação de falhas.">
<style>
:root{--bg:#0D1117;--fg:#E6EDF3;--muted:#8B949E;--card:#161B22;--line:#30363D;--ok:#3FB950;--okbg:#12261E;--bad:#F85149;--badbg:#2D1214;--acc:#3FB950;--link:#58A6FF;--code:#11161D;color-scheme:dark}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--fg);font:16px/1.6 -apple-system,"Segoe UI",Inter,Roboto,"Helvetica Neue",Arial,sans-serif}
main{max-width:960px;margin:0 auto;padding:48px 24px 64px}
.eyebrow{margin:0 0 8px;color:var(--acc);font-size:12px;font-weight:600;letter-spacing:2px;text-transform:uppercase}
h1{font-size:32px;line-height:1.15;margin:0 0 8px} h2{font-size:20px;line-height:1.15;font-weight:600;margin:48px 0 16px}
.meta,.u,.k{color:var(--muted)} a{color:var(--link)}
.meta{max-width:65ch}
.banner{display:flex;align-items:center;gap:16px;margin:24px 0;padding:16px 24px;border-radius:12px;font-weight:600;border:1px solid}
.banner.ok{background:var(--okbg);color:var(--ok);border-color:#238636} .banner.fail{background:var(--badbg);color:var(--bad);border-color:#DA3633}
.banner b{font-size:24px}
.cards{display:grid;grid-template-columns:repeat(auto-fit,minmax(200px,1fr));gap:16px}
.card{background:var(--card);border:1px solid var(--line);border-radius:12px;padding:16px 24px;display:flex;flex-direction:column;gap:4px}
.k{font-size:12px;text-transform:uppercase;letter-spacing:1px}.v{font-size:32px;line-height:1.15;font-weight:700;font-variant-numeric:tabular-nums}.u{font-size:14px}
.topo{background:var(--card);border:1px solid var(--line);border-radius:12px;padding:16px}
.topo svg{width:100%;height:auto;display:block}
.topo text{fill:var(--fg);font:13px ui-monospace,SFMono-Regular,Consolas,monospace}.topo .t{font:600 15px -apple-system,"Segoe UI",sans-serif}
.topo rect{fill:var(--code);stroke:var(--acc);stroke-opacity:.6} .topo line{stroke:var(--acc);stroke-width:2.5}
table{width:100%;border-collapse:collapse;background:var(--card);border:1px solid var(--line);border-radius:12px;overflow:hidden}
td,th{padding:8px 16px;border-bottom:1px solid var(--line);text-align:left;vertical-align:top} tr:last-child td{border-bottom:0}
th{font-size:12px;text-transform:uppercase;letter-spacing:1px;color:var(--muted);font-weight:600}
code,pre{font:13px/1.5 ui-monospace,SFMono-Regular,Consolas,monospace}
.pill{display:inline-block;min-width:64px;text-align:center;padding:2px 8px;border-radius:99px;font-size:12px;font-weight:700}
.PASS{background:var(--okbg);color:var(--ok)} .FAIL{background:var(--badbg);color:var(--bad)}
details{background:var(--card);border:1px solid var(--line);border-radius:12px;margin:8px 0}
summary{cursor:pointer;padding:8px 16px;font-weight:600} pre{margin:0;padding:16px;background:var(--code);overflow-x:auto;border-top:1px solid var(--line)}
footer{margin-top:48px;font-size:14px}
</style></head><body><main>
<p class="eyebrow">Redes · Laboratório</p>
<h1>Lab de redes com Containerlab</h1>
<p class="meta">Três containers (client, roteador Linux e servidor web) sobem no GitHub Actions a cada push. Esta página mostra a saída real da última execução.</p>
<div class="banner $STATUS"><b>$OK/$TOTAL</b> $LABEL</div>
<div class="cards">
HTML
card "Testes" "$OK/$TOTAL" "aprovados"
card "Latência" "$(m latencia_ms)" "ms (média, client → server)"
card "Banda" "$(m banda_mbps)" "Mbit/s (TCP, client → r1)"
card "Saltos" "$(m saltos)" "no traceroute até o server"
cat <<'HTML'
</div>
<h2>Topologia</h2>
<div class="topo"><svg viewBox="0 0 760 170" role="img" aria-label="client 10.0.1.10 ligado ao r1 pela rede 10.0.1.0/24; r1 ligado ao server 10.0.2.10 pela rede 10.0.2.0/24">
<line x1="190" y1="70" x2="300" y2="70"/><line x1="460" y1="70" x2="570" y2="70"/>
<rect x="20" y="25" width="170" height="90" rx="10"/><rect x="300" y="25" width="160" height="90" rx="10"/><rect x="570" y="25" width="170" height="90" rx="10"/>
<text class="t" x="105" y="58" text-anchor="middle">client</text><text x="105" y="84" text-anchor="middle">10.0.1.10</text>
<text class="t" x="380" y="58" text-anchor="middle">r1 (roteador)</text><text x="380" y="80" text-anchor="middle">10.0.1.1</text><text x="380" y="100" text-anchor="middle">10.0.2.1 · NAT</text>
<text class="t" x="655" y="58" text-anchor="middle">server</text><text x="655" y="84" text-anchor="middle">10.0.2.10 · nginx</text>
<text x="245" y="150" text-anchor="middle">10.0.1.0/24</text><text x="515" y="150" text-anchor="middle">10.0.2.0/24</text>
</svg></div>
<h2>Testes</h2>
<table><tr><th>Status</th><th>Teste</th><th>O que verifica</th></tr>
HTML
while IFS=$'\t' read -r id st desc; do
  [ -z "$id" ] && continue
  printf '<tr><td><span class="pill %s">%s</span></td><td><code>%s</code></td><td>%s</td></tr>\n' \
    "$st" "$([ "$st" = PASS ] && echo passou || echo falhou)" "$id" "$(printf '%s' "$desc" | esc)"
done < <(cat out/results.tsv 2>/dev/null)
[ "$TOTAL" -gt 0 ] || printf '<tr><td><span class="pill FAIL">falhou</span></td><td></td><td>O lab não subiu; veja o log da execução.</td></tr>\n'
echo '</table><h2>Saídas reais</h2>'
raw "traceroute do client ao server" out/traceroute.txt " open"
raw "tcpdump no r1 (eth2), sem NAT: origem 10.0.1.10" out/tcpdump-sem-nat.txt " open"
raw "tcpdump no r1 (eth2), com NAT: origem 10.0.2.1" out/tcpdump-com-nat.txt " open"
raw "ping client → server (10 pacotes)" out/ping.txt
raw "iperf3 client → r1" out/iperf3.txt
raw "ip route get 10.0.2.10 no r1 com a máscara errada" out/rota-mascara-errada.txt
raw "curl do client ao server" out/curl.txt
cat <<HTML
<footer class="meta">Gerado em $(date -u '+%d/%m/%Y %H:%M UTC') · commit <code>${SHA:0:7}</code>${CLAB:+ · containerlab $CLAB} ·
<a href="$RUN">execução no GitHub Actions</a> · <a href="$SRV/$REPO">repositório</a></footer>
</main></body></html>
HTML
} > site/index.html
