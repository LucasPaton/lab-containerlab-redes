<p align="center"><img src="docs/banner.svg" width="100%" alt="Lab Containerlab: roteamento, NAT e falhas testados a cada push"></p>

<p align="center">
  <a href="https://github.com/LucasPaton/lab-containerlab-redes/actions/workflows/lab.yml"><img src="https://github.com/LucasPaton/lab-containerlab-redes/actions/workflows/lab.yml/badge.svg" alt="lab"></a>
  <a href="https://containerlab.dev"><img src="https://img.shields.io/badge/Containerlab%200.83.0-0D1117?style=flat-square" alt="Containerlab 0.83.0"></a>
  <img src="https://img.shields.io/badge/netshoot%20%C2%B7%20nginx-0D1117?style=flat-square&logo=docker&logoColor=3FB950" alt="Docker: netshoot e nginx">
  <img src="https://img.shields.io/badge/GitHub%20Pages-0D1117?style=flat-square&logo=github&logoColor=3FB950" alt="GitHub Pages">
  <a href="./LICENSE"><img src="https://img.shields.io/badge/licen%C3%A7a%20GPL--2.0-0D1117?style=flat-square" alt="Licença GPL-2.0"></a>
</p>

# Laboratório de redes com Containerlab

**Uma rede roteada inteira em containers, com roteamento, NAT, desempenho e falhas provados por 11 testes a cada push.**
Cliente, roteador Linux com NAT e servidor web sobem no GitHub Actions; o CI publica uma página com a saída real
dos testes (traceroute, tcpdump com e sem NAT, ping e iperf3).

**[Resultados ao vivo](https://lucaspaton.github.io/lab-containerlab-redes/) · [Plano de endereçamento](#plano-de-endereçamento) · [Como rodar](#como-rodar) · [Guia de estudo](laboratorio.md)**

[![Página de resultados do laboratório: 11 de 11 testes aprovados, latência, banda e topologia](docs/resultados-pages.png)](https://lucaspaton.github.io/lab-containerlab-redes/)

## Visão geral

Laboratório prático de **análise de tráfego e protocolos de rede**. O Containerlab sobe três containers ligados por links virtuais (pares veth), e o roteador é um Linux comum, com `ip_forward` e `iptables`. Dá para estudar camadas 2 a 4, roteamento, NAT e troubleshooting sem nenhum equipamento físico.

Tudo o que o guia ensina e tem resultado verificável é conferido por um script no CI. A cada push na `main`, a página de resultados é atualizada com as saídas reais.

```mermaid
flowchart LR
  C["client<br/>eth1 10.0.1.10/24"] -- "10.0.1.0/24" --- R["r1 · roteador Linux<br/>eth1 10.0.1.1 · eth2 10.0.2.1<br/>ip_forward + MASQUERADE"]
  R -- "10.0.2.0/24" --- S["server · nginx<br/>eth1 10.0.2.10/24"]
```

## O que o projeto demonstra

- **Roteamento** entre duas redes, com rota padrão no client, rota estática de volta no server e `traceroute` passando pelo roteador.
- **NAT (MASQUERADE)** no r1: o `tcpdump` mostra a origem dos pacotes antes e depois da tradução.
- **Desempenho**: latência média e perda com `ping`, banda TCP com `iperf3`.
- **Simulação de falhas** com recuperação: queda de link e máscara de rede errada.
- **Ferramentas de diagnóstico**: `tcpdump`, `ping`, `traceroute`, `ip route get`, `iperf3`, `netcat`, `dig` e `curl`.

## Arquitetura

### Plano de endereçamento

| Rede | Prefixo | Link (Containerlab) | Gateway | Uso |
|---|---|---|---|---|
| LAN do client | `10.0.1.0/24` | `client:eth1` ↔ `r1:eth1` | `10.0.1.1` (r1) | Origem dos testes |
| LAN do server | `10.0.2.0/24` | `r1:eth2` ↔ `server:eth1` | `10.0.2.1` (r1) | Servidor web |
| Gerência | rede `clab` do Docker | `eth0` de cada nó | do Docker | Criada pelo Containerlab; não faz parte do lab |

| Nó | Interface | Endereço | Imagem | Rotas configuradas |
|---|---|---|---|---|
| client | eth1 | `10.0.1.10/24` | `nicolaka/netshoot` | `default via 10.0.1.1` (substitui a padrão da gerência) |
| r1 | eth1 | `10.0.1.1/24` | `nicolaka/netshoot` | conectadas: `10.0.1.0/24` e `10.0.2.0/24` |
| r1 | eth2 | `10.0.2.1/24` | | padrão continua pela `eth0` (gerência) |
| server | eth1 | `10.0.2.10/24` | `nginx:alpine` | `10.0.1.0/24 via 10.0.2.1` (rota de volta) |

O `server` é um nginx enxuto (busybox), sem `tcpdump` nem `iperf3`, por isso as capturas e a medição de banda usam o r1.

### Como o roteamento e o NAT são configurados

A topologia inteira está em [`topologia.yml`](./topologia.yml). Cada nó roda comandos `exec` logo depois de subir; não há imagem customizada:

```yaml
r1:
  kind: linux
  image: nicolaka/netshoot
  exec:
    - sysctl -w net.ipv4.ip_forward=1
    - ip addr add 10.0.1.1/24 dev eth1
    - ip addr add 10.0.2.1/24 dev eth2
```

- **Encaminhamento**: `net.ipv4.ip_forward=1` faz o kernel do r1 repassar pacotes entre eth1 e eth2. Com `0`, o gateway responde ao ping, mas o server não (seção 4.1 do guia).
- **Ida**: o client usa `ip route replace default via 10.0.1.1`. O `replace` é necessário porque o container já nasce com rota padrão pela `eth0` de gerência.
- **Volta**: o server mantém a padrão da gerência e ganha só `ip route add 10.0.1.0/24 via 10.0.2.1`. Sem essa rota, o pedido chega e a resposta sai pelo lado errado.
- **NAT**: não sobe ligado. O teste (e o guia) liga e desliga a regra na hora:

```bash
iptables -t nat -A POSTROUTING -o eth2 -j MASQUERADE   # liga: origem vira 10.0.2.1
iptables -t nat -D POSTROUTING -o eth2 -j MASQUERADE   # desliga
```

Como o server já tem rota de volta, o NAT aqui é didático: a conectividade funciona com ou sem ele, e o que muda é a origem que o server enxerga.

### Estrutura do projeto

```
topologia.yml              definição dos 3 nós, endereços, rotas e 2 links
tests/smoke.sh             11 testes: roteamento, NAT, desempenho e falhas
tests/report.sh            gera a página de resultados a partir de out/
.github/workflows/lab.yml  CI: deploy, testes, artefato e GitHub Pages
laboratorio.md             guia de estudo completo
quick-reference.md         comandos principais
```

## Como rodar

Pré-requisitos: Linux ou WSL2, Docker e um usuário com `sudo` ([instalação do Containerlab](https://containerlab.dev/install/)).

```bash
# Docker e Containerlab
curl -fsSL https://get.docker.com | sh && sudo usermod -aG docker $USER   # depois, saia e entre na sessão
bash -c "$(curl -sL https://get.containerlab.dev)"

# Laboratório
git clone https://github.com/LucasPaton/lab-containerlab-redes.git
cd lab-containerlab-redes
sudo containerlab deploy -t topologia.yml --reconfigure
bash tests/smoke.sh            # testes (resultado em out/)
bash tests/report.sh           # página em site/index.html
sudo containerlab destroy -t topologia.yml --cleanup
```

Os containers se chamam `clab-lab-containerlab-redes-<nó>`, por exemplo `docker exec -it clab-lab-containerlab-redes-r1 sh`.

### Guia de estudo

O [`laboratorio.md`](./laboratorio.md) traz os experimentos passo a passo, com o resultado esperado de cada um. O [`quick-reference.md`](./quick-reference.md) reúne os comandos principais.

| # | Seção | Conteúdo |
|---|---|---|
| 1 | [Configuração inicial](./laboratorio.md#1-configuração-inicial) | Subir a topologia, IPs, MACs, ping |
| 2 | [Captura de pacotes](./laboratorio.md#2-captura-de-pacotes) | `tcpdump` em tempo real e em `.pcap` |
| 3 | [Análise de protocolos](./laboratorio.md#3-análise-de-tráfego-e-protocolos) | Camadas 2, 3 e 4: MAC, TTL, ICMP |
| 4 | [Roteamento](./laboratorio.md#4-roteamento-entre-redes) | `ip_forward`, `ip route`, `traceroute` |
| 5 | [NAT](./laboratorio.md#5-nat) | MASQUERADE e captura com e sem NAT |
| 6 | [Testes avançados](./laboratorio.md#6-testes-avançados) | `iperf3`, `netcat`, `curl`, `dig` |
| 7 | [Simulação de falhas](./laboratorio.md#7-simulação-de-falhas) | Link down e máscara errada |

## Testes e CI

O workflow [`lab.yml`](.github/workflows/lab.yml) instala o Containerlab, sobe a topologia e roda [`tests/smoke.sh`](tests/smoke.sh). Cada teste grava uma linha `id  PASS|FAIL  descrição` em `out/results.tsv`; as métricas vão para `out/metrics.tsv` e as saídas brutas para `out/*.txt`.

| Grupo | Teste | Como é verificado |
|---|---|---|
| Roteamento | `ping-gw` | `ping -c 2 -W 1 10.0.1.1` do client |
| | `ping-server` | `ping -c 2 -W 1 10.0.2.10` do client, atravessando o r1 |
| | `traceroute` | `traceroute -n` com regex: salto 1 é `10.0.1.1` e salto 2 é `10.0.2.10` |
| | `http` | `curl` do client ao server e `grep nginx` na resposta |
| Desempenho | `iperf3` | `iperf3 -s -1` no r1, cliente de 3 s no client; passa se extrair um valor em Mbit/s |
| NAT | `nat-off-src` | `tcpdump -i eth2 -c 2 icmp` no r1 durante um ping; a origem é `10.0.1.10` |
| | `nat-on-src` | mesma captura com a regra MASQUERADE; a origem é `10.0.2.1` |
| Falhas | `link-down` | `ip link set eth2 down` no r1; o ping ao server **tem de falhar** |
| | `link-up` | `ip link set eth2 up`, espera 2 s; o ping volta |
| | `mask-wrong` | troca `10.0.2.1/24` por `/30` na eth2; o ping **tem de falhar** |
| | `mask-fixed` | volta para `/24`; o ping volta |

O que as falhas provam:

- **Link down**: sem a eth2, o r1 perde a rota conectada `10.0.2.0/24`, e `10.0.2.10` cai na rota padrão da gerência. O ping só expira, sem erro ICMP, enquanto o gateway continua respondendo: o problema fica localizado depois do r1.
- **Máscara errada**: `10.0.2.1/30` cobre só `10.0.2.0` a `10.0.2.3`, então o server deixa de ser vizinho direto. O script salva `ip route get 10.0.2.10` (`out/rota-mascara-errada.txt`), que mostra o pacote saindo pela `eth0`.

Além dos testes, o script registra latência média e perda (10 pings com intervalo de 0,2 s), banda e número de saltos. Esses valores viram os cartões da página.

### Pipeline de CI

```mermaid
sequenceDiagram
  participant GH as GitHub push ou PR
  participant Lab as job lab ubuntu-latest
  participant Clab as Containerlab 0.83.0
  participant Pages as job deploy Pages
  GH->>Lab: dispara o workflow
  Lab->>Lab: checkout sem credenciais persistidas
  Lab->>Clab: instala versão fixa e faz deploy de topologia.yml
  Lab->>Clab: tests/smoke.sh via docker exec nos 3 nós
  Clab-->>Lab: out/results.tsv, metrics.tsv e saídas brutas
  Lab->>Lab: tests/report.sh gera site/index.html
  Lab->>Lab: publica out e site como artefato
  Lab->>Clab: destroy --cleanup, sempre
  alt push na main ou execução manual
    Lab->>Pages: artefato do Pages
    Pages->>Pages: deploy-pages publica a página
  else pull request
    Lab-->>GH: só o status do check
  end
```

- Em **pull requests** o workflow só valida; na **`main`** (e em `workflow_dispatch`) também publica a página.
- Os passos de relatório, artefato e Pages usam `!cancelled()`: se um teste falhar, a página é publicada mesmo assim, mostrando o que falhou.
- `concurrency` agrupa por ref com `cancel-in-progress: false`: um push novo espera a execução anterior terminar em vez de cancelá-la.

### Detalhes de implementação

- **Helper único de checagem**: todo teste passa por `check id descrição comando...`, que roda o comando, descarta a saída e grava PASS/FAIL. O teste negativo usa `fails()`, que inverte o resultado do ping.

```bash
check() { local id=$1 desc=$2; shift 2
  if "$@" >/dev/null 2>&1; then s=PASS; else s=FAIL; fi
  printf '%s\t%s\t%s\n' "$id" "$s" "$desc" | tee -a out/results.tsv; }
fails() { bash -c "! $D exec $P-client ping -c 2 -W 1 $1"; }
```

- **Captura sincronizada**: `capture()` sobe o `tcpdump` em background no r1 (`docker exec -d`, `-c 2`), espera 2 s, pinga do client e copia o arquivo. Rodar na eth2 é o ponto onde a diferença entre sem NAT e com NAT aparece.
- **Restauração em `trap EXIT`**: `restore()` religa a eth2, remove a regra de NAT e volta a máscara para `/24` se ela estiver em `/30`. Roda mesmo se um teste quebrar no meio, então o lab nunca fica em estado alterado.
- **Código de saída**: a última linha é `! grep -q FAIL out/results.tsv`. Qualquer FAIL faz o job falhar, e o badge reflete isso.
- **Docker com ou sem sudo**: o script testa se `/var/run/docker.sock` é gravável e usa `sudo docker` só quando precisa.
- **Página estática sem dependências**: `report.sh` gera HTML com `printf` e heredoc, escapando `&`, `<` e `>` das saídas com `sed` antes de colocar em `<pre>`.

### Segurança do pipeline

- `permissions: contents: read` no workflow; `pages: write` e `id-token: write` só no job `deploy`.
- `actions/checkout` com `persist-credentials: false`: o token não fica no `.git` enquanto os testes rodam.
- Versão do Containerlab fixada (`-v 0.83.0`) no instalador.
- Os containers não expõem portas no host; tudo roda dentro do runner e é destruído no fim (`if: always()`).

## Decisões técnicas

- **Roteador Linux** (netshoot com `ip_forward` e `iptables`) em vez de imagem de roteador comercial: roda em qualquer máquina e no runner gratuito do GitHub, sem licença. Custo: não exercita CLI de fabricante nem protocolos de roteamento dinâmico.
- **Configuração por `exec` no `topologia.yml`** em vez de Dockerfile próprio: o plano de endereçamento fica legível num arquivo só. Custo: os comandos rodam a cada deploy, e não há validação de que cada um deu certo além dos testes.
- **Testes em shell puro** em vez de um framework (pytest, Robot): cada verificação é o mesmo comando que o guia ensina, então o teste também documenta o laboratório. Custo: asserções por `grep` e regex, mais frágeis a mudanças no formato de saída das ferramentas.
- **Falhas e NAT aplicados em tempo de execução** e desfeitos no `trap`, em vez de topologias separadas: um deploy só cobre todos os cenários. Custo: os testes são sequenciais e dependem da ordem.
- **Publicar a página mesmo com falha**: a página mostra o estado real da última execução, inclusive o vermelho.

## Limitações e próximos passos

- A sincronização da captura usa `sleep 2`; num runner muito lento o `tcpdump` pode não estar pronto e o teste de NAT falhar sem motivo de rede.
- O `iperf3` mede client → r1 sobre veth, dentro da mesma máquina. O número serve para comparar execuções, não representa um link real.
- Só IPv4 e um único salto roteado; não há roteamento dinâmico (OSPF/BGP), VLAN nem firewall de filtragem.

## Autor

Lucas Paton · [LinkedIn](https://www.linkedin.com/in/lucas-paton-120620268) · [GitHub](https://github.com/LucasPaton)

## Licença

[GPL-2.0](./LICENSE)
