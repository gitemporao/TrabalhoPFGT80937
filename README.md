# Trabalho Pratico de Programacao Funcional - Fase 2

## Tema: Sistema de Loja Online e Gestao de Stock
Aplicacao desenvolvida em Haskell para gestao de produtos, inventario/stock e processamento de encomendas.

---

## 1. Identificacao do Grupo
- **Aluno:** Guilherme Temporao (Al80937)
- **Repositorio GitHub:** [https://github.com/gitemporao/TrabalhoPFGT80937](https://github.com/gitemporao/TrabalhoPFGT80937)

---

## 2. Descricao do Problema e Evolucao
O objetivo desta aplicacao e fornecer um nucleo funcional puro para gerir o catalogo de produtos, controlar niveis de stock em armazem, processar encomendas de clientes e gerar estatisticas de vendas.

Na **Fase 1** foram definidos os tipos de dados base e as primeiras operacoes recursivas.  
Na **Fase 2**, o projeto evoluiu para explorar mecanismos tipicos da programacao funcional em Haskell:
- **Funcoes de Ordem Superior (HOF):** funcoes que recebem ou devolvem funcoes (`filtrarProdutos`, `aplicarAjustePreco`, `descontoPercentual`, `atualizarPrecosSe`, `ordenarPor`).
- **Pipelines e Transformacao de Dados:** uso de `map`, `filter`, `foldl` e composicao funcional (`.`) no modulo `Stats.hs`.
- **Tratamento Explicito de Erros:** uso de `Maybe` e `Either ErroLoja a` para validar produtos, abater stock e processar ou cancelar encomendas em seguranca, encadeando operacoes com notacao `do`, `traverse` e `foldM` (o primeiro erro interrompe o processamento).
- **Separacao entre Logica e IO:** toda a logica de dominio e estatisticas reside nos modulos puros (`src/`), ficando `app/Main.hs` apenas responsavel por mostrar resultados.

---

## 3. Modulos do Projeto

### `src/Model.hs`
- **Tipos de dados algebricos:** `Categoria` (deriva `Enum` e `Bounded`, permitindo percorrer todas as categorias com `[minBound .. maxBound]`), `EstadoEncomenda` (`Pendente | Paga | Enviada | Cancelada`) e `ErroLoja` (erros explicitos do dominio).
- **Registos (Records):** `Produto`, `ItemEncomenda`, `Encomenda`.
- **Sinonimos de Tipos:** `ProdutoId`, `Nome`, `Preco`, `Quantidade`, `EncomendaId`.

### `src/Domain.hs`
- **Base recursiva (Fase 1):** `adicionarProduto`, `procurarProduto`, `produtosPorCategoria`, `produtosStockBaixo`, `totalProdutos`, `atualizarStock`, `totalEncomenda`, `aplicarDesconto`, `produtoMaisCaro`.
- **Validacoes e erros com `Either` (Fase 2):**
  - `validarProduto`: verifica nome nao vazio, preco positivo e stock nao negativo;
  - `procurarProdutoOuErro`: devolve `Left (ProdutoNaoEncontrado pid)` se nao existir;
  - `retirarStock`: valida quantidade e disponibilidade em stock (`Left StockInsuficiente`);
  - `totalEncomendaSeguro`: calcula total garantindo que a encomenda nao esta vazia e todos os produtos existem;
  - `processarEncomenda`: valida estado `Pendente`, abate o stock de todos os itens e atualiza o estado para `Paga`;
  - `cancelarEncomenda`: impede o cancelamento de encomendas ja enviadas ou canceladas.

### `src/Stats.hs`
- **HOF e Pipelines (Fase 2):**
  - `nomesEmStock`, `nomesAcessiveis`: pipelines com `map`, `filter` e `.`;
  - `valorTotalInventario`, `valorInventarioCategoria`, `totalUnidadesStock`, `totalVendasEfetuadas`: agregacoes com `foldl`, `filter` e `map`;
  - `atualizarPrecosSe` e `descontoPercentual`: aplicacao seletiva de funcoes de preco;
  - `ordenarPor` e `topProdutosCaros`: ordenacao generica com comparador por parametro;
  - `resumoPorCategoria`: resumo estatistico por categoria.

### `src/DataFixtures.hs`
- Dados de teste divididos entre **casos normais**, **casos limite** (ex: produto com stock `0`, descontos na fronteira de `100.0 EUR`) e **situacoes de erro** (encomenda sem stock, produto inexistente, encomenda vazia, produtos invalidos).

---

## 4. Estrutura das Pastas

```text
TrabalhoPFGT80937/
├── src/
│   ├── Model.hs               -- Tipos de dados, registos e ErroLoja
│   ├── Domain.hs              -- Regras de dominio, recursao e validacoes (Maybe/Either)
│   ├── Stats.hs               -- HOFs, pipelines (map/filter/fold) e estatisticas
│   └── DataFixtures.hs        -- Casos de teste normais, limite e de erro
├── app/
│   └── Main.hs                -- Camada de IO para demonstracao no terminal
├── test/
│   └── Spec.hs                -- Suite de testes unitarios (Fase 1 e Fase 2)
├── loja-online-stock.cabal    -- Configuracao do pacote Cabal
├── cabal.project              -- Projeto Cabal
├── README.md                  -- Documentacao do projeto
└── .gitignore                 -- Ficheiros temporarios ignorados
```

---

## 5. Como Compilar e Executar

### Utilizando o Cabal
Executar a aplicacao de demonstracao:
```bash
cabal run
```

Executar a suite de testes:
```bash
cabal test --test-show-details=direct
```
A suite mostra `[OK]`/`[ERRO]` para cada teste e termina com codigo de saida diferente de zero se algum teste falhar, pelo que `cabal test` reporta corretamente as falhas.

### Utilizando o GHCi (Terminal Interativo)
```bash
cabal repl
```

Exemplos de testes interativos:
```haskell
-- Pipeline de valor total do inventario
valorTotalInventario produtosExemplo

-- Aplicar 20% de desconto apenas a categoria Livros
atualizarPrecosSe ((== Livros) . prodCategoria) (descontoPercentual 20.0) produtosExemplo

-- Processar encomenda valida vs erro de stock
processarEncomenda encomenda1 produtosExemplo
processarEncomenda encomendaSemStock produtosExemplo
```
