---
title: "Loja Online e Gestão de Stock"
subtitle: "Relatório final — Trabalho Prático de Programação Funcional (Fase 3)"
author: "Guilherme Temporão (Al80937)"
---

# 1. Projeto

**Problema.** Uma pequena loja online precisa de manter o catálogo de produtos, controlar o stock em armazém e
acompanhar as encomendas dos clientes desde a criação até ao envio. Feito à mão (por exemplo numa folha de
cálculo), este controlo é sujeito a erros: vender produtos sem stock, perder o rasto a encomendas pagas,
ou introduzir preços e quantidades inválidos.

**Objetivos.**

- Modelar o domínio (produtos, categorias, encomendas e os respetivos estados) com tipos de dados próprios.
- Implementar as regras de negócio como funções puras, com erros explícitos e sem estados inválidos.
- Ler e gravar os dados em ficheiros de texto, tratando com segurança dados externos mal formados.
- Disponibilizar uma aplicação de terminal completa e demonstrável, com relatórios de inventário e vendas.

# 2. Requisitos

| Área | Funcionalidade |
|---|---|
| Catálogo | Listar produtos, procurar por id, filtrar por categoria, adicionar produto (validado e sem ids repetidos) |
| Stock | Listar produtos com stock baixo, repor stock, abater stock ao pagar, devolver stock ao cancelar |
| Preços | Aplicar promoções percentuais a uma categoria |
| Encomendas | Criar, pagar (`processar`), enviar e cancelar, respeitando o ciclo de vida |
| Relatórios | Inventário, valor em stock, resumo por categoria, top de preços, encomendas por estado, faturação |
| Ficheiros | Carregar e gravar `produtos.csv` e `encomendas.csv`; exportar `relatorio.txt` |
| Robustez | Linhas inválidas são reportadas com o número da linha, ignoradas e mantidas no ficheiro ao gravar; erros de IO não terminam a aplicação de forma abrupta |

Ciclo de vida de uma encomenda:

```text
Pendente --processar--> Paga --enviar--> Enviada
    |                    |
    +----cancelar--------+--> Cancelada   (se estava Paga, o stock é devolvido)
```

# 3. Modelo

Os tipos estão em `Model.hs`. As decisões principais foram:

- **Records** para as entidades (`Produto`, `ItemEncomenda`, `Encomenda`, `Loja`), o que dá nomes claros aos
  campos e funções de acesso automáticas (`prodStock`, `encEstado`, ...).
- **Sinónimos de tipos** (`ProdutoId`, `Preco`, `Quantidade`, ...) para tornar as assinaturas legíveis.
- **Tipos algébricos de soma** para os valores fechados do domínio: `Categoria` e `EstadoEncomenda`. Ambos
  derivam `Enum` e `Bounded`, o que permite percorrer todos os valores com `[minBound .. maxBound]` (usado
  no parsing, no resumo por categoria e na contagem por estado) sem repetir a lista à mão.
- **Uma encomenda guarda ids de produtos e quantidades**, e não cópias dos produtos. Enquanto
  está pendente, o total é calculado com os preços atuais do catálogo.
- **O valor pago fica na encomenda** (`encValorPago :: Maybe Preco`). É fixado por `processarEncomenda`, para
  que uma promoção posterior não altere a faturação de vendas já feitas. O `Maybe` distingue as encomendas
  que nunca foram pagas.
- **Erros como dados.** `ErroLoja` enumera as falhas de negócio (`StockInsuficiente pid pedido disponivel`,
  `EstadoInvalido estado`, ...). `ErroParsing` enumera as falhas de leitura (`CampoInvalido`,
  `ValorDesconhecido`, `NumeroCamposErrado`, `IdRepetido`, ...) e `ErroLinha` associa-lhes o número e o texto da linha.
  Como os erros são valores, podem ser comparados nos testes e convertidos em mensagens num único sítio.

```haskell
data EstadoEncomenda = Pendente | Paga | Enviada | Cancelada
    deriving (Show, Eq, Enum, Bounded)

data Loja = Loja
    { lojaProdutos   :: [Produto]
    , lojaEncomendas :: [Encomenda]
    } deriving (Show, Eq)
```

# 4. Arquitetura

```text
             +-------------------+        +--------------------+
 terminal -> |   app/Main.hs     | -----> |  Persistencia.hs   | <-> ficheiros .csv / .txt
             |  (ciclo, IO)      |        |  (IO de ficheiros) |
             +---------+---------+        +---------+----------+
                       |                            |
          ------------ | ---- fronteira IO / puro --|-------------------
                       v                            v
                 Comandos.hs  ---------------->  Parsing.hs     Relatorios.hs
          (interpretar, executar)                 (texto <-> dados) (dados -> texto)
                       |                            |                 |
                       +------------> Domain.hs, Stats.hs <-----------+
                                            |
                                         Model.hs
```

| Módulo | Responsabilidade |
|---|---|
| `Model` | Tipos do domínio e dos erros |
| `Domain` | Regras de negócio (Fases 1–3) |
| `Stats` | Funções de ordem superior, pipelines e estatísticas |
| `Parsing` | Texto para dados (com validação) e dados para texto |
| `Relatorios` | Tabelas, relatório global e mensagens de erro |
| `Comandos` | Interpretação dos comandos e execução pura sobre a `Loja` |
| `Persistencia` | Leitura e escrita de ficheiros, com captura de exceções de IO |
| `Main` | Ciclo de interação com o utilizador |

A regra seguida foi: **só `Persistencia` e `Main` fazem IO**, e ambos se limitam a ler texto, chamar funções
puras e escrever o resultado. O ponto central é a função

```haskell
executar :: Operacao -> Loja -> Either ErroLoja (Loja, String)
```

que recebe o estado atual da loja e devolve o novo estado e a mensagem a mostrar, ou um erro. O `Main` não
conhece nenhuma regra de negócio: apenas passa o estado de uma iteração para a seguinte. Por isso toda a
aplicação pode ser testada sem terminal (ver secção 7).

Os comandos estão divididos em dois tipos: `Operacao` (operações puras sobre a loja) e `Pedido`, que
acrescenta as ações que só o `Main` sabe fazer (`Guardar`, `ExportarRelatorio`, `Sair`). Assim o próprio tipo
mostra o que é puro e o que precisa de IO.

# 5. Programação funcional

**Recursão (Fase 1 e parsing).** Funções como `procurarProduto`, `retirarStock` ou `separarPor` são
definidas por recursão estrutural sobre listas, com pattern matching nos casos base:

```haskell
separarPor :: Char -> String -> [String]
separarPor sep texto =
    case break (== sep) texto of
        (campo, [])        -> [campo]
        (campo, _ : resto) -> campo : separarPor sep resto
```

**Funções de ordem superior e composição.** `atualizarPrecosSe` recebe um predicado e uma função de preço;
`descontoPercentual` devolve uma função. A promoção do comando `promocao` é apenas a combinação das duas:

```haskell
atualizarPrecosSe ((== cat) . prodCategoria) (descontoPercentual perc) prods
```

**Pipelines com `map`, `filter` e folds.**

```haskell
nomesEmStock = map prodNome . filter ((> 0) . prodStock)

devolverStock itens prods =
    foldr (\item -> atualizarStock (itemProdId item) (itemQtd item)) prods itens
```

**Polimorfismo com type classes.** Um único parser serve para qualquer tipo enumerável, o que evita escrever
um parser para `Categoria` e outro para `EstadoEncomenda`:

```haskell
parseEnum :: (Show a, Enum a, Bounded a) => String -> String -> Either ErroParsing a
parseEnum nomeTipo texto =
    case filter ((== normalizar texto) . normalizar . show) [minBound .. maxBound] of
        (valor : _) -> Right valor
        []          -> Left (ValorDesconhecido nomeTipo (aparar texto))
```

**Avaliação estrita onde é necessária.** O Haskell lê ficheiros de forma preguiçosa. Para poder regravar o
mesmo ficheiro na mesma execução, `Persistencia.lerTexto` força a leitura completa (`evaluate (length c)`)
antes de o fechar.

# 6. Tratamento de erros

- **`Maybe`** para ausência normal de resultado: `procurarProduto`, `produtoMaisCaro []`.
- **`Either ErroLoja`** para operações de negócio que podem falhar. As operações encadeiam-se com notação
  `do`, `traverse` e `foldM`, e o primeiro erro interrompe o resto:

  ```haskell
  Processar eid -> do
      enc            <- procurarEncomenda eid encs
      (prods', paga) <- processarEncomenda enc prods
      total          <- valorEncomenda paga prods
      alterar (Loja prods' (substituirEncomenda paga encs)) (...)
  ```

  Como o estado só é substituído no fim, **uma operação que falha nunca deixa a loja meio alterada**. Por
  exemplo, numa encomenda com dois itens em que o segundo não tem stock, o stock do primeiro também não é
  abatido.
- **`Either ErroParsing`** na leitura de dados externos. Cada linha é lida de forma independente e
  `partitionEithers` separa registos válidos de erros. Uma linha inválida produz um aviso com o número da
  linha e é ignorada, sem impedir a leitura das restantes. O parsing reutiliza `validarProduto` do domínio,
  por isso um ficheiro não pode introduzir dados que a aplicação rejeitaria por comando. As linhas
  rejeitadas são regravadas tal como estavam no fim do ficheiro, para poderem ser corrigidas.
- **Números fora dos limites.** `precoValido` rejeita `NaN` e infinitos, e `parseInteiro` lê primeiro para
  `Integer`, porque ler diretamente para `Int` daria a volta em números demasiado grandes.
- **Codificação do terminal.** Um carácter inválido é substituído em vez de terminar o programa.
- **Erros de IO** (ficheiro inexistente, sem permissões) são capturados com `try` em `Persistencia` e
  convertidos em `Left String`. A aplicação mostra a mensagem e termina com código de erro, em vez de
  terminar com uma exceção não tratada.
- **Alterações por guardar.** O `Main` guarda a última versão gravada e compara-a com a atual (`Eq` derivado):
  `sair` recusa terminar se houver alterações por gravar.

# 7. Testes

A suite (`test/Spec.hs`, executada com `cabal test`) tem **69 testes**. Cada teste é um nome e uma condição
booleana, e o programa termina com código de erro se algum falhar, pelo que o `cabal test` reporta as falhas
corretamente.

| Grupo | N.º | Exemplos |
|---|---|---|
| Fase 1 e 2 (domínio, HOF, `Either`) | 24 | totais, descontos na fronteira de 100 EUR, stock insuficiente |
| Parsing | 17 | linhas válidas e inválidas, espaços, maiúsculas, `escrever ∘ ler = id` |
| Operações da Fase 3 | 8 | id duplicado, repor stock, cancelar com devolução de stock |
| Comandos | 13 | interpretação de comandos, fluxo criar → processar → enviar |
| Relatórios | 2 | formatação de preços e totais do relatório |
| Ficheiros (IO) | 5 | carregar `data/`, ficheiro com erros, pasta inexistente, gravar e voltar a ler, manter linhas rejeitadas |

Dois exemplos representativos:

```haskell
verificar "Escrever e voltar a ler produtos devolve os mesmos dados"
    (parseProdutos (produtosParaTexto [] produtosExemplo) == (produtosExemplo, []))

verificar "Fluxo completo: criar, processar e enviar nova encomenda"
    (let resultado = depoisDe (NovaEncomenda "Rita" [ItemEncomenda 104 3]) lojaExemplo
                       >>= depoisDe (Processar 4)
                       >>= depoisDe (Enviar 4)
     in fmap (stockDe 104) resultado == Right (Just 9) && ...)
```

O segundo teste mostra uma vantagem da arquitetura: uma sessão completa de comandos é testada como uma cadeia
de funções puras, sem simular o terminal.

# 8. Evolução

| Fase | Principais alterações |
|---|---|
| Fase 1 | Tipos `Produto`, `Encomenda`, `Categoria`, `EstadoEncomenda`; funções recursivas de pesquisa, filtragem, stock e totais; dados de teste. |
| Fase 2 | Funções de ordem superior e pipelines (`Stats`); tipo `ErroLoja` e validações com `Either`; testes de casos limite e de erro. Revisão após a fase: a suite passou a falhar com código de erro, o código com `Either` passou a usar `do`/`traverse`/`foldM`, e `Categoria` passou a derivar `Enum`/`Bounded`. |
| Fase 3 | Módulos `Parsing`, `Relatorios`, `Comandos` e `Persistencia`; tipo `Loja` e erros de parsing com número de linha; leitura e escrita de ficheiros; linha de comandos interativa; operações de reposição, envio e cancelamento com devolução de stock; 45 testes novos, incluindo testes de integração com ficheiros; README, relatório e apresentação finais. |

# 9. Conclusões

O projeto cumpre os objetivos: a aplicação é completa e demonstrável de ponta a ponta. A lógica está
concentrada em funções puras e testáveis, e os dados externos são sempre validados antes de entrarem no
sistema. A divisão entre `Operacao` (pura) e `Pedido` (com IO), e a função `executar`, que transforma uma
loja noutra, foram as decisões que mais simplificaram o desenvolvimento e os testes.

**Limitações.**

- Os preços usam `Double`, que pode acumular erros de arredondamento. Numa aplicação real seria preferível
  representar valores em cêntimos (`Int`) ou usar um tipo decimal.
- As listas são percorridas linearmente (por exemplo na procura por id). Para catálogos grandes, `Data.Map`
  seria mais eficiente.
- O formato `;` não permite o carácter `;` dentro dos nomes.
- Os comentários (`#`) escritos pelo utilizador nos ficheiros não são mantidos ao gravar.
- A gravação substitui os ficheiros diretamente. Uma falha a meio da escrita poderia deixá-los incompletos.

**Possíveis extensões.** Clientes como entidade própria, histórico de movimentos de stock, encomendas com
desconto por cliente, um formato standard (CSV com aspas ou JSON) e uma interface web.

# 10. Contribuições

| Elemento | Contribuição |
|---|---|
| Guilherme Temporão (Al80937) | Proposta, modelação, implementação de todos os módulos, testes e documentação (trabalho individual). |
