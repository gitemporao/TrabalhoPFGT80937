module Parsing
    ( -- * Utilitarios de texto
      separarPor
    , aparar
      -- * Parsing de valores e registos
    , parseEnum
    , parseCampo
    , parseInteiro
    , parseProduto
    , parseItem
    , parseItens
    , parseEncomenda
      -- * Parsing de ficheiros completos
    , parseProdutos
    , parseEncomendas
      -- * Serializacao (escrita)
    , produtoParaLinha
    , encomendaParaLinha
    , itensParaTexto
    , produtosParaTexto
    , encomendasParaTexto
    ) where

import Data.Char (isSpace, toLower)
import Data.Either (partitionEithers)
import Data.List (intercalate)
import Text.Read (readMaybe)

import Model
import Domain (precoValido, validarProduto, valorMaximo)

-- ============================================================================
-- Formato dos ficheiros (texto simples, campos separados por ';')
--
--   produtos.csv   : id;nome;categoria;preco;stock
--                    101;Rato Sem Fios;Informatica;25.0;15
--
--   encomendas.csv : id;cliente;estado;itens;valorPago   (valorPago vazio se nunca foi paga)
--                    1;Joao Silva;Pendente;101x2,102x1;
--                    2;Maria Santos;Paga;104x2;45.0
--
-- Linhas vazias e linhas comecadas por '#' (comentarios/cabecalho) sao ignoradas.
-- ============================================================================


-- ============================================================================
-- Utilitarios de texto
-- ============================================================================

-- Divide um texto em campos usando um separador (recursivo)
separarPor :: Char -> String -> [String]
separarPor sep texto =
    case break (== sep) texto of
        (campo, [])        -> [campo]
        (campo, _ : resto) -> campo : separarPor sep resto

-- Remove espacos no inicio e no fim de um texto
aparar :: String -> String
aparar = tirarInicio . reverse . tirarInicio . reverse
  where
    tirarInicio = dropWhile isSpace

-- Normaliza texto para comparacoes sem diferenca entre maiusculas e minusculas
normalizar :: String -> String
normalizar = map toLower . aparar


-- ============================================================================
-- Parsing de valores
-- ============================================================================

-- Le um valor de qualquer tipo enumeravel (Categoria, EstadoEncomenda, ...)
-- comparando com o nome de cada construtor, sem distinguir maiusculas/minusculas
parseEnum :: (Show a, Enum a, Bounded a) => String -> String -> Either ErroParsing a
parseEnum nomeTipo texto =
    case filter ((== normalizar texto) . normalizar . show) [minBound .. maxBound] of
        (valor : _) -> Right valor
        []          -> Left (ValorDesconhecido nomeTipo (aparar texto))

-- Le um campo numerico (ou outro tipo com instancia Read) de forma segura
parseCampo :: Read a => String -> String -> Either ErroParsing a
parseCampo nomeCampo texto =
    maybe (Left (CampoInvalido nomeCampo (aparar texto))) Right (readMaybe (aparar texto))

-- Le um inteiro, rejeitando valores fora dos limites. A leitura passa por Integer
-- porque ler diretamente para Int daria a volta em numeros demasiado grandes
parseInteiro :: String -> String -> Either ErroParsing Int
parseInteiro nomeCampo texto = do
    n <- parseCampo nomeCampo texto :: Either ErroParsing Integer
    if abs n <= valorMaximo
        then Right (fromInteger n)
        else Left (CampoInvalido nomeCampo (aparar texto))

-- Converte uma linha "id;nome;categoria;preco;stock" num Produto validado
parseProduto :: String -> Either ErroParsing Produto
parseProduto linha =
    case map aparar (separarPor ';' linha) of
        [txtId, nome, txtCat, txtPreco, txtStock] -> do
            pid   <- parseInteiro "id" txtId
            cat   <- parseEnum "categoria" txtCat
            preco <- parseCampo "preco" txtPreco
            stock <- parseInteiro "stock" txtStock
            either (Left . DadosInvalidos) Right (validarProduto (Produto pid nome cat preco stock))
        campos -> Left (NumeroCamposErrado 5 (length campos))

-- Converte "101x2" num ItemEncomenda (produto 101, 2 unidades)
parseItem :: String -> Either ErroParsing ItemEncomenda
parseItem texto =
    case separarPor 'x' (normalizar texto) of
        [txtId, txtQtd] -> do
            pid <- parseInteiro "produto do item" txtId
            qtd <- parseInteiro "quantidade do item" txtQtd
            if qtd <= 0
                then Left (DadosInvalidos (QuantidadeInvalida qtd))
                else Right (ItemEncomenda pid qtd)
        _ -> Left (CampoInvalido "item (formato idxquantidade)" (aparar texto))

-- Converte "101x2,102x1" na lista de itens (texto vazio = lista vazia)
parseItens :: String -> Either ErroParsing [ItemEncomenda]
parseItens texto
    | null (aparar texto) = Right []
    | otherwise           = traverse parseItem (separarPor ',' texto)

-- Le o valor pago, coerente com o estado: vazio se Pendente, obrigatorio se Paga ou
-- Enviada, e opcional se Cancelada (pode ter sido cancelada antes ou depois de paga)
parseValorPago :: EstadoEncomenda -> String -> Either ErroParsing (Maybe Preco)
parseValorPago estado texto
    | null (aparar texto) && estado `elem` [Pendente, Cancelada] = Right Nothing
    | estado == Pendente = invalido
    | otherwise = do
        valor <- parseCampo "valor pago" texto
        if precoValido valor then Right (Just valor) else invalido
  where
    invalido = Left (CampoInvalido "valor pago" (aparar texto))

-- Converte uma linha "id;cliente;estado;itens;valorPago" numa Encomenda
parseEncomenda :: String -> Either ErroParsing Encomenda
parseEncomenda linha =
    case map aparar (separarPor ';' linha) of
        [txtId, cliente, txtEstado, txtItens, txtValor] -> do
            eid    <- parseInteiro "id" txtId
            estado <- parseEnum "estado" txtEstado
            itens  <- parseItens txtItens
            valor  <- parseValorPago estado txtValor
            if null cliente
                then Left (DadosInvalidos NomeVazio)
                else Right (Encomenda eid cliente itens estado valor)
        campos -> Left (NumeroCamposErrado 5 (length campos))


-- ============================================================================
-- Parsing de ficheiros completos
-- ============================================================================

-- Linhas com conteudo util, numeradas a partir de 1 (ignora vazias e comentarios)
linhasUteis :: String -> [(Int, String)]
linhasUteis = filter (util . snd) . zip [1 ..] . lines
  where
    util l = not (null (aparar l)) && take 1 (aparar l) /= "#"

-- Aplica um parser a cada linha util e separa os registos validos dos erros.
-- Cada registo leva a linha de origem (numero e texto). Uma linha invalida nao impede a leitura das restantes.
parseLinhas :: (String -> Either ErroParsing a) -> String -> ([((Int, String), a)], [ErroLinha])
parseLinhas parser conteudo = (validos, erros)
  where
    (erros, validos) = partitionEithers (map lerLinha (linhasUteis conteudo))
    lerLinha (n, l) = either (Left . ErroLinha n l) (\x -> Right ((n, l), x)) (parser l)

-- Rejeita registos cujo id ja apareceu numa linha anterior (fica o primeiro)
semIdsRepetidos :: (a -> Int) -> [((Int, String), a)] -> ([a], [ErroLinha])
semIdsRepetidos obterId = go []
  where
    go _ [] = ([], [])
    go vistos (((n, l), x) : resto)
        | obterId x `elem` vistos = (oks, ErroLinha n l (IdRepetido (obterId x)) : errs)
        | otherwise               = (x : oks', errs')
      where
        (oks, errs)   = go vistos resto
        (oks', errs') = go (obterId x : vistos) resto

-- Le o conteudo de produtos.csv: (produtos validos, erros por linha)
parseProdutos :: String -> ([Produto], [ErroLinha])
parseProdutos conteudo = (prods, errosParse ++ errosIds)
  where
    (comLinha, errosParse) = parseLinhas parseProduto conteudo
    (prods, errosIds)      = semIdsRepetidos prodId comLinha

-- Le o conteudo de encomendas.csv: (encomendas validas, erros por linha)
parseEncomendas :: String -> ([Encomenda], [ErroLinha])
parseEncomendas conteudo = (encs, errosParse ++ errosIds)
  where
    (comLinha, errosParse) = parseLinhas parseEncomenda conteudo
    (encs, errosIds)       = semIdsRepetidos encId comLinha


-- ============================================================================
-- Serializacao: conversao inversa, de dados para texto
-- ============================================================================

produtoParaLinha :: Produto -> String
produtoParaLinha p =
    intercalate ";"
        [show (prodId p), prodNome p, show (prodCategoria p), show (prodPreco p), show (prodStock p)]

itensParaTexto :: [ItemEncomenda] -> String
itensParaTexto = intercalate "," . map (\i -> show (itemProdId i) ++ "x" ++ show (itemQtd i))

encomendaParaLinha :: Encomenda -> String
encomendaParaLinha e =
    intercalate ";"
        [show (encId e), encCliente e, show (encEstado e), itensParaTexto (encItens e)
        , maybe "" show (encValorPago e)]

-- Conteudo completo de cada ficheiro. As linhas rejeitadas na leitura sao mantidas no
-- fim, tal como estavam, para que o utilizador as possa corrigir
produtosParaTexto :: [ErroLinha] -> [Produto] -> String
produtosParaTexto rejeitadas prods =
    unlines ("# id;nome;categoria;preco;stock" : map produtoParaLinha prods ++ map erroTexto rejeitadas)

encomendasParaTexto :: [ErroLinha] -> [Encomenda] -> String
encomendasParaTexto rejeitadas encs =
    unlines ("# id;cliente;estado;itens;valorPago" : map encomendaParaLinha encs ++ map erroTexto rejeitadas)
