module Model where

-- Sinonimos de tipos para tornar as assinaturas claras
type ProdutoId    = Int
type Nome         = String
type Preco        = Double
type Quantidade   = Int
type EncomendaId  = Int

-- Categorias possiveis de produtos na loja
data Categoria
    = Informatica
    | Roupa
    | Livros
    | Casa
    deriving (Show, Eq, Enum, Bounded)

-- Representacao de um produto em catalogo/armazem
data Produto = Produto
    { prodId         :: ProdutoId
    , prodNome       :: Nome
    , prodCategoria  :: Categoria
    , prodPreco      :: Preco
    , prodStock      :: Quantidade
    } deriving (Show, Eq)

-- Item que faz parte de uma encomenda (id do produto e quantas unidades)
data ItemEncomenda = ItemEncomenda
    { itemProdId :: ProdutoId
    , itemQtd    :: Quantidade
    } deriving (Show, Eq)

-- Estado de processamento da encomenda
data EstadoEncomenda
    = Pendente
    | Paga
    | Enviada
    | Cancelada
    deriving (Show, Eq, Enum, Bounded)

-- Representacao de uma encomenda feita por um cliente
data Encomenda = Encomenda
    { encId        :: EncomendaId
    , encCliente   :: Nome
    , encItens     :: [ItemEncomenda]
    , encEstado    :: EstadoEncomenda
    , encValorPago :: Maybe Preco   -- total fixado no pagamento (Nothing se nunca foi paga)
    } deriving (Show, Eq)

-- Erros explicitos do dominio para usar com Either
data ErroLoja
    = ProdutoNaoEncontrado ProdutoId
    | StockInsuficiente ProdutoId Quantidade Quantidade  -- id, pedido, disponivel
    | QuantidadeInvalida Quantidade
    | PrecoInvalido Preco
    | NomeVazio
    | EncomendaVazia
    | EstadoInvalido EstadoEncomenda
    | ProdutoDuplicado ProdutoId
    | EncomendaNaoEncontrada EncomendaId
    deriving (Show, Eq)

-- ============================================================================
-- Fase 3: Estado da aplicacao e erros de leitura de dados externos
-- ============================================================================

-- Estado completo da loja (o que e lido e guardado em ficheiro)
data Loja = Loja
    { lojaProdutos   :: [Produto]
    , lojaEncomendas :: [Encomenda]
    } deriving (Show, Eq)

-- Erros possiveis ao interpretar uma linha de texto vinda do exterior
data ErroParsing
    = NumeroCamposErrado Int Int        -- esperados, encontrados
    | CampoInvalido String String       -- nome do campo, texto lido
    | ValorDesconhecido String String   -- tipo de valor, texto lido
    | DadosInvalidos ErroLoja           -- linha bem formada mas rejeitada pelas regras do dominio
    | IdRepetido Int                    -- id ja usado numa linha anterior
    deriving (Show, Eq)

-- Erro de parsing associado a linha do ficheiro onde ocorreu.
-- Guarda o texto original para que a linha nao se perca ao regravar o ficheiro.
data ErroLinha = ErroLinha
    { erroNumLinha :: Int
    , erroTexto    :: String
    , erroDetalhe  :: ErroParsing
    } deriving (Show, Eq)

-- Linhas rejeitadas na leitura de cada ficheiro
data Rejeitadas = Rejeitadas
    { rejProdutos   :: [ErroLinha]
    , rejEncomendas :: [ErroLinha]
    } deriving (Show, Eq)
