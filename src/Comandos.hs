module Comandos
    ( Pedido (..)
    , Operacao (..)
    , interpretar
    , executar
    , textoAjuda
    ) where

import Data.Char (toLower)

import Model
import Domain
import Stats (atualizarPrecosSe, descontoPercentual)
import Parsing
import Relatorios

-- ============================================================================
-- Um pedido do utilizador e uma operacao pura sobre a loja ou uma acao de IO
-- (guardar, exportar, sair) que so o Main sabe executar.
-- ============================================================================

data Pedido
    = Executar Operacao
    | Guardar
    | ExportarRelatorio
    | Sair
    | SairSemGuardar
    deriving (Show, Eq)

data Operacao
    = Ajuda
    | ListarProdutos
    | ListarCategoria Categoria
    | ListarStockBaixo Quantidade
    | VerProduto ProdutoId
    | AdicionarProduto Produto
    | Repor ProdutoId Quantidade
    | Promocao Categoria Double
    | ListarEncomendas
    | NovaEncomenda Nome [ItemEncomenda]
    | Processar EncomendaId
    | Enviar EncomendaId
    | Cancelar EncomendaId
    | MostrarRelatorio
    deriving (Show, Eq)


-- ============================================================================
-- Interpretacao (parsing) de uma linha escrita pelo utilizador
-- ============================================================================

interpretar :: String -> Either String Pedido
interpretar linha =
    case words linha of
        []                -> Left ""
        (cmd : args) -> interpretarComando (map toLower cmd) args (resto linha)
  where
    -- texto depois da primeira palavra (para argumentos com espacos)
    resto = aparar . dropWhile (/= ' ') . aparar

interpretarComando :: String -> [String] -> String -> Either String Pedido
interpretarComando cmd args resto =
    case (cmd, args) of
        ("ajuda", [])            -> op Ajuda
        ("produtos", [])         -> op ListarProdutos
        ("categoria", [c])       -> op . ListarCategoria =<< campo (parseEnum "categoria" c)
        ("stock-baixo", [n])     -> op . ListarStockBaixo =<< campo (parseInteiro "limite" n)
        ("produto", [i])         -> op . VerProduto =<< campo (parseInteiro "id" i)
        ("adicionar", _ : _)     -> op . AdicionarProduto =<< campo (parseProduto resto)
        ("repor", [i, q])        -> op =<< (Repor <$> campo (parseInteiro "id" i) <*> campo (parseInteiro "quantidade" q))
        ("promocao", [c, p])     -> do
            cat  <- campo (parseEnum "categoria" c)
            perc <- campo (parseCampo "percentagem" p)
            if percentagemValida perc
                then op (Promocao cat perc)
                else Left "a percentagem tem de estar entre 0 e 100 (exclusive)"
        ("encomendas", [])       -> op ListarEncomendas
        ("encomenda", _ : _)     ->
            case separarPor ';' resto of
                [cliente, itens] -> op . NovaEncomenda (aparar cliente) =<< campo (parseItens itens)
                _                -> Left "uso: encomenda <cliente>;<idxqtd,idxqtd,...>"
        ("processar", [i])       -> op . Processar =<< campo (parseInteiro "id" i)
        ("enviar", [i])          -> op . Enviar =<< campo (parseInteiro "id" i)
        ("cancelar", [i])        -> op . Cancelar =<< campo (parseInteiro "id" i)
        ("relatorio", [])        -> op MostrarRelatorio
        ("exportar", [])         -> Right ExportarRelatorio
        ("guardar", [])          -> Right Guardar
        ("sair", [])             -> Right Sair
        ("sair!", [])            -> Right SairSemGuardar
        _ -> Left ("comando invalido: " ++ show cmd ++ " (escreva 'ajuda' para ver os comandos)")
  where
    op = Right . Executar
    campo = either (Left . descreverErroParsing) Right


-- ============================================================================
-- Execucao pura de uma operacao: devolve a nova loja e a mensagem a mostrar
-- ============================================================================

executar :: Operacao -> Loja -> Either ErroLoja (Loja, String)
executar operacao loja@(Loja prods encs) =
    case operacao of
        Ajuda               -> mostrar textoAjuda
        ListarProdutos      -> mostrar (tabelaProdutos prods)
        ListarCategoria c   -> mostrar (tabelaProdutos (produtosPorCategoria c prods))
        ListarStockBaixo n  -> mostrar (tabelaProdutos (produtosStockBaixo n prods))
        VerProduto pid      -> mostrar . tabelaProdutos . (: []) =<< procurarProdutoOuErro pid prods
        ListarEncomendas    -> mostrar (listaEncomendas prods encs)
        MostrarRelatorio    -> mostrar (relatorioCompleto loja)

        AdicionarProduto p  -> do
            prods' <- inserirProdutoNovo p prods
            alterar (loja { lojaProdutos = prods' }) ("Produto " ++ show (prodId p) ++ " adicionado.")

        Repor pid q         -> do
            prods' <- reporStock pid q prods
            alterar (loja { lojaProdutos = prods' })
                    ("Stock do produto " ++ show pid ++ " aumentado em " ++ show q ++ " unidades.")

        Promocao cat perc   ->
            alterar (loja { lojaProdutos = atualizarPrecosSe ((== cat) . prodCategoria) (descontoPercentual perc) prods })
                    ("Desconto de " ++ show perc ++ "% aplicado a categoria " ++ show cat ++ ".")

        NovaEncomenda cliente itens -> do
            enc <- criarEncomenda (proximoIdEncomenda encs) cliente itens prods
            alterar (loja { lojaEncomendas = encs ++ [enc] })
                    ("Encomenda " ++ show (encId enc) ++ " criada (Pendente).")

        Processar eid       -> do
            enc            <- procurarEncomenda eid encs
            (prods', paga) <- processarEncomenda enc prods
            total          <- valorEncomenda paga prods
            alterar (Loja prods' (substituirEncomenda paga encs))
                    ("Encomenda " ++ show eid ++ " paga (" ++ formatarPreco total ++ "). Stock atualizado.")

        Enviar eid          -> do
            enviada <- enviarEncomenda =<< procurarEncomenda eid encs
            alterar (loja { lojaEncomendas = substituirEncomenda enviada encs })
                    ("Encomenda " ++ show eid ++ " enviada.")

        Cancelar eid        -> do
            enc                 <- procurarEncomenda eid encs
            (prods', cancelada) <- cancelarEncomendaComStock enc prods
            alterar (Loja prods' (substituirEncomenda cancelada encs))
                    ("Encomenda " ++ show eid ++ " cancelada."
                     ++ (if encEstado enc == Paga then " Stock devolvido." else ""))
  where
    mostrar texto     = Right (loja, texto)
    alterar novaLoja m = Right (novaLoja, m)

textoAjuda :: String
textoAjuda =
    unlines
        [ "Comandos disponiveis:"
        , "  produtos                          lista todos os produtos"
        , "  produto <id>                      mostra um produto"
        , "  categoria <categoria>             produtos de uma categoria (" ++ nomes ++ ")"
        , "  stock-baixo <n>                   produtos com stock <= n"
        , "  adicionar <id;nome;cat;preco;stock>  adiciona um produto novo"
        , "  repor <id> <qtd>                  repoe stock de um produto"
        , "  promocao <categoria> <perc>       aplica desconto de perc% a uma categoria"
        , "  encomendas                        lista todas as encomendas"
        , "  encomenda <cliente>;<101x2,...>   cria uma encomenda pendente"
        , "  processar <id>                    paga a encomenda e abate o stock"
        , "  enviar <id>                       marca uma encomenda paga como enviada"
        , "  cancelar <id>                     cancela (devolve stock se ja estava paga)"
        , "  relatorio                         mostra o relatorio completo"
        , "  exportar                          grava o relatorio em relatorio.txt"
        , "  guardar                           grava produtos e encomendas nos ficheiros"
        , "  sair | sair!                      termina (sair! descarta alteracoes)"
        ]
  where
    nomes = unwords (map show [minBound .. maxBound :: Categoria])
