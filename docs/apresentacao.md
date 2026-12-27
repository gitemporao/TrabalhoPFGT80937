---
title: "Loja Online e Gestão de Stock"
subtitle: "Apresentação e defesa — Fase 3"
author: "Guilherme Temporão (Al80937)"
---

<section class="slide">
## 1. Problema e objetivos

- Gerir o **catálogo**, o **stock** e as **encomendas** de uma loja online.
- Evitar estados inválidos: vender sem stock, preços negativos, encomendas em estados impossíveis.
- Ler e gravar dados em **ficheiros**, tratando com segurança dados mal formados.
- Aplicação de terminal **completa**, com relatórios de inventário e vendas.

```text
ficheiros .csv -> Parsing -> núcleo funcional puro -> Relatórios -> terminal / ficheiros
```
</section>

<section class="slide">
## 2. Modelação

```haskell
data Categoria       = Informatica | Roupa | Livros | Casa
    deriving (Show, Eq, Enum, Bounded)
data EstadoEncomenda = Pendente | Paga | Enviada | Cancelada
    deriving (Show, Eq, Enum, Bounded)

data Produto   = Produto   { prodId, prodNome, prodCategoria, prodPreco, prodStock }
data Encomenda = Encomenda { encId, encCliente, encItens :: [ItemEncomenda], encEstado
                           , encValorPago :: Maybe Preco }
data Loja      = Loja      { lojaProdutos :: [Produto], lojaEncomendas :: [Encomenda] }
```

- Encomendas guardam **ids e quantidades**, e não cópias dos produtos, para não haver dados duplicados.
- O **valor pago** é fixado no pagamento: uma promoção posterior não altera a faturação.
- Erros são **dados**: `ErroLoja` (negócio) e `ErroParsing` + número da linha (ficheiros).
</section>

<section class="slide">
## 3. Arquitetura

| Puro | IO |
|---|---|
| `Model`, `Domain`, `Stats` | `Persistencia` (ficheiros) |
| `Parsing` (texto ↔ dados) | `Main` (terminal) |
| `Relatorios` (dados → texto) | |
| `Comandos` (interpretar + executar) | |

```haskell
executar :: Operacao -> Loja -> Either ErroLoja (Loja, String)
```

- O `Main` só passa o estado de uma iteração para a seguinte: **não contém regras de negócio**.
- `Pedido = Executar Operacao | Guardar | ExportarRelatorio | Sair`: o tipo separa o que é puro do que é IO.
</section>

<section class="slide">
## 4. Programação funcional no código

```haskell
-- Recursão
separarPor sep texto = case break (== sep) texto of
    (campo, [])        -> [campo]
    (campo, _ : resto) -> campo : separarPor sep resto

-- HOF + composição: promoção = predicado + função de preço
atualizarPrecosSe ((== cat) . prodCategoria) (descontoPercentual perc) prods

-- Pipelines e folds
nomesEmStock = map prodNome . filter ((> 0) . prodStock)
devolverStock itens prods = foldr (\i -> atualizarStock (itemProdId i) (itemQtd i)) prods itens

-- Type classes: um parser para qualquer enumeração
parseEnum :: (Show a, Enum a, Bounded a) => String -> String -> Either ErroParsing a
```
</section>

<section class="slide">
## 5. Tratamento de erros

```haskell
Processar eid -> do
    enc            <- procurarEncomenda eid encs          -- EncomendaNaoEncontrada
    (prods', paga) <- processarEncomenda enc prods         -- EstadoInvalido, StockInsuficiente
    total          <- valorEncomenda paga prods
    alterar (Loja prods' (substituirEncomenda paga encs)) ...
```

- `Maybe` para ausência; `Either` para falhas, com o primeiro erro a interromper o resto.
- Uma operação falhada **nunca deixa a loja meio alterada**.
- Ficheiros: cada linha é validada à parte (`partitionEithers`), com avisos do tipo
  `produtos.csv, linha 3: valor invalido no campo preco: "oitenta"`.
- Erros de IO capturados com `try`; `sair` avisa se houver alterações por guardar.
</section>

<section class="slide">
## 6. Demonstração

1. `cabal run loja-online-stock`: carrega os dados de `data/`.
2. `produtos`, `categoria livros`, `stock-baixo 2`
3. `processar 1` (com sucesso) e `processar 4` (stock insuficiente)
4. `enviar 2`, `cancelar 3` (não é permitido cancelar uma encomenda enviada)
5. `encomenda Rita Lopes;104x1,108x2` e depois `processar 5`
6. `adicionar 109;Mochila Portatil;Casa;29.99;6`, depois tentar um id repetido e uma categoria inválida
7. `promocao informatica 10`, `relatorio`, `exportar`
8. `sair` (recusa, há alterações), `guardar`, `sair`
9. `cabal run loja-online-stock -- data/exemplo-erros`: mostra os avisos de parsing

Versão automática: `cabal run -v0 loja-online-stock -- data < docs/demo.txt`
</section>

<section class="slide">
## 7. Testes

- **69 testes** em `test/Spec.hs`; `cabal test` falha se algum teste falhar.
- Domínio (Fases 1–2), parsing, operações da Fase 3, comandos, relatórios e ficheiros.
- Propriedade de ida e volta: `parseProdutos (produtosParaTexto [] ps) == (ps, [])`.
- Sessões completas testadas sem terminal:

```haskell
depoisDe (NovaEncomenda "Rita" [ItemEncomenda 104 3]) lojaExemplo
    >>= depoisDe (Processar 4)
    >>= depoisDe (Enviar 4)
```
</section>

<section class="slide">
## 8. Conclusões

- Aplicação completa: **ficheiros → validação → núcleo puro → relatórios**.
- A decisão mais útil foi `executar :: Operacao -> Loja -> Either ErroLoja (Loja, String)`, que torna
  toda a lógica testável.

**Limitações e extensões**

- `Double` nos preços (alternativa: cêntimos em `Int`); listas em vez de `Data.Map`.
- Escrita não atómica dos ficheiros; `;` não é permitido nos nomes.
- Próximos passos: clientes como entidade, histórico de stock, CSV standard/JSON.
</section>

<section class="slide">
## Perguntas prováveis do júri (preparação)

- **Porque `Either` e não exceções?** Os erros ficam no tipo da função, o compilador obriga a tratá-los e
  podem ser comparados nos testes.
- **Onde está o IO?** Apenas em `Persistencia` e `Main`; tudo o resto é puro.
- **Porque `foldr` em `devolverStock`?** Aplica uma transformação por item, partindo da lista inicial.
- **Porque é que a leitura é estrita?** Para fechar o ficheiro antes de o regravar na mesma execução.
- **Como garantem que um ficheiro não introduz dados inválidos?** `parseProduto` reutiliza `validarProduto`.
- **Uma promoção altera vendas passadas?** Não. `processarEncomenda` guarda o total em `encValorPago`.
- **O que acontece se o segundo item de uma encomenda não tiver stock?** `processarItens` (com `foldM`)
  devolve `Left` e a loja original mantém-se.
</section>
