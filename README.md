# Loja Online e Gestao de Stock — Trabalho Pratico de Programacao Funcional (Fase 3, versao final)

Aplicacao de terminal, escrita em Haskell, para gerir o catalogo de uma loja online, o stock em armazem e o
ciclo de vida das encomendas (criar, pagar, enviar, cancelar). Os dados sao lidos de ficheiros de texto,
validados, processados por um nucleo funcional puro e gravados de volta em ficheiro, juntamente com um
relatorio de inventario e vendas.

```text
ficheiros .csv -> Parsing (validacao) -> nucleo funcional puro -> Relatorios -> terminal / ficheiros
```

- **Aluno:** Guilherme Temporao (Al80937)
- **Repositorio:** <https://github.com/gitemporao/TrabalhoPFGT80937>
- **Relatorio final:** [`docs/relatorio.pdf`](docs/relatorio.pdf) (fonte em [`docs/relatorio.md`](docs/relatorio.md))
- **Apoio a apresentacao:** [`docs/apresentacao.pdf`](docs/apresentacao.pdf) e guiao de demonstracao [`docs/demo.txt`](docs/demo.txt)

---

## 1. Requisitos

- GHC >= 8.10 e `cabal-install` >= 3.0 (testado com GHC 9.4.7 e cabal 3.8).
- Sem dependencias externas: a biblioteca e a aplicacao usam apenas `base`; os testes usam tambem
  `directory`, que vem incluido com o GHC.

## 2. Compilar, executar e testar

Na pasta do projeto:

```bash
cabal build
```

```bash
cabal run loja-online-stock
```

Por omissao a aplicacao le os dados da pasta `data/`. Pode indicar outra pasta como argumento:

```bash
cabal run loja-online-stock -- data/exemplo-erros
```

Executar a demonstracao completa de forma automatica (os comandos sao lidos de um ficheiro):

```bash
cabal run -v0 loja-online-stock -- data < docs/demo.txt
```

> O guiao termina com `guardar`, que regrava `data/produtos.csv` e `data/encomendas.csv`.
> Para repor os dados originais depois da demonstracao: `git checkout -- data/`.

Correr os testes (69 testes; o programa termina com erro se algum falhar):

```bash
cabal test --test-show-details=direct
```

Explorar as funcoes no GHCi:

```bash
cabal repl
```

## 3. Utilizacao

Ao arrancar, a aplicacao carrega `produtos.csv` e `encomendas.csv`, mostra avisos para as linhas invalidas
(que sao ignoradas, sem impedir a leitura das restantes, e mantidas no fim do ficheiro ao `guardar`) e apresenta a linha de comandos `loja>`.

| Comando | Descricao |
|---|---|
| `produtos` | Lista todos os produtos |
| `produto <id>` | Mostra um produto |
| `categoria <categoria>` | Produtos de uma categoria (`Informatica`, `Roupa`, `Livros`, `Casa`) |
| `stock-baixo <n>` | Produtos com stock menor ou igual a `n` |
| `adicionar <id;nome;cat;preco;stock>` | Adiciona um produto (com validacao) |
| `repor <id> <qtd>` | Repoe stock de um produto |
| `promocao <categoria> <perc>` | Aplica um desconto de `perc`% a uma categoria |
| `encomendas` | Lista as encomendas com o respetivo total |
| `encomenda <cliente>;<101x2,102x1>` | Cria uma encomenda pendente |
| `processar <id>` | Paga a encomenda e abate o stock (falha se nao houver stock) |
| `enviar <id>` | Marca como enviada uma encomenda paga |
| `cancelar <id>` | Cancela a encomenda; se ja estava paga, devolve o stock |
| `relatorio` | Mostra o relatorio completo |
| `exportar` | Grava o relatorio em `<pasta>/relatorio.txt` |
| `guardar` | Grava produtos e encomendas nos ficheiros |
| `sair` / `sair!` | Termina (`sair` recusa se houver alteracoes por guardar; `sair!` descarta-as) |

Os nomes dos comandos, categorias e estados nao distinguem maiusculas de minusculas.

Exemplo:

```text
loja> processar 1
Encomenda 1 paga (130.00 EUR). Stock atualizado.

loja> processar 4
Erro: stock insuficiente do produto 105 (pedido 3, disponivel 1)
```

## 4. Formato dos ficheiros

Texto simples, um registo por linha, campos separados por `;`. Linhas vazias e linhas comecadas por `#` sao
ignoradas.

`data/produtos.csv` — `id;nome;categoria;preco;stock`

```text
# id;nome;categoria;preco;stock
101;Rato Sem Fios;Informatica;25.0;15
```

`data/encomendas.csv` — `id;cliente;estado;itens;valorPago`, com os itens no formato `idProdutoxQuantidade` separados
por virgulas:

```text
# id;cliente;estado;itens;valorPago
1;Joao Silva;Pendente;101x2,102x1;
2;Maria Santos;Paga;104x2;45.0
```

O `valorPago` e fixado no pagamento, por isso promocoes posteriores nao alteram a faturacao. Fica vazio nas
encomendas pendentes e e obrigatorio nas pagas e enviadas.

A pasta `data/exemplo-erros/` contem ficheiros com erros propositados (preco nao numerico, categoria e estado
desconhecidos, campos em falta, nome vazio, preco negativo, id repetido, quantidade 0) para demonstrar o
tratamento seguro dos dados externos.

## 5. Arquitetura e modulos

| Modulo | Responsabilidade | Puro? |
|---|---|---|
| `src/Model.hs` | Tipos do dominio: `Produto`, `Encomenda`, `Loja`, `Categoria`, `EstadoEncomenda`, erros `ErroLoja`, `ErroParsing`, `ErroLinha` | Sim |
| `src/Domain.hs` | Regras de negocio: pesquisa, stock, encomendas, validacoes com `Maybe`/`Either` | Sim |
| `src/Stats.hs` | Funcoes de ordem superior, pipelines (`map`/`filter`/folds) e estatisticas | Sim |
| `src/Parsing.hs` | Leitura segura de texto para dados (com numero da linha nos erros) e escrita inversa | Sim |
| `src/Relatorios.hs` | Formatacao de tabelas, relatorio global e mensagens de erro | Sim |
| `src/Comandos.hs` | Interpretacao dos comandos do utilizador e execucao pura sobre a `Loja` | Sim |
| `src/Persistencia.hs` | Leitura e escrita dos ficheiros, com captura de erros de IO | IO |
| `src/DataFixtures.hs` | Dados de exemplo usados nos testes e no GHCi | Sim |
| `app/Main.hs` | Ciclo de comandos no terminal (unico ponto de interacao com o utilizador) | IO |
| `test/Spec.hs` | 69 testes: Fases 1 e 2, parsing, comandos, relatorios e ficheiros | IO |

Toda a logica esta em funcoes puras; o IO limita-se a `Persistencia` (ficheiros) e `Main` (terminal).

## 6. Estrutura das pastas

```text
TrabalhoPFGT80937/
├── app/Main.hs                 -- ciclo de comandos (IO)
├── src/                        -- nucleo funcional e persistencia
│   ├── Model.hs  Domain.hs  Stats.hs  Parsing.hs
│   ├── Relatorios.hs  Comandos.hs  Persistencia.hs  DataFixtures.hs
├── test/Spec.hs                -- suite de testes
├── data/                       -- dados da loja
│   ├── produtos.csv  encomendas.csv
│   └── exemplo-erros/          -- ficheiros com erros propositados
├── docs/
│   ├── relatorio.pdf / .md     -- relatorio final
│   ├── apresentacao.pdf / .md  -- diapositivos de apoio a apresentacao
│   └── demo.txt                -- guiao de comandos para a demonstracao
├── loja-online-stock.cabal
├── cabal.project
└── README.md
```

## 7. Evolucao por fases

- **Fase 1:** tipos de dados, registos e funcoes recursivas sobre o catalogo e as encomendas.
- **Fase 2:** funcoes de ordem superior, pipelines, estatisticas e tratamento de erros com `Maybe`/`Either`.
- **Fase 3:** leitura e escrita de ficheiros, parsing e validacao de dados externos, linha de comandos,
  relatorios, ciclo de vida completo das encomendas, testes de integracao e documentacao final.
