module DataFixtures where

import Model

-- Produtos em catalogo para teste (inclui caso normal e caso limite com stock 0)
produtosExemplo :: [Produto]
produtosExemplo =
    [ Produto 101 "Rato Sem Fios" Informatica 25.0 15
    , Produto 102 "Teclado Mecanico" Informatica 80.0 5
    , Produto 103 "Camisola Algodao" Roupa 30.0 2
    , Produto 104 "Livro Haskell Basico" Livros 22.5 12
    , Produto 105 "Candeeiro Secretaria" Casa 35.0 1
    , Produto 106 "Monitor 24 Polegadas" Informatica 150.0 0   -- Caso limite: stock 0
    ]

-- Produtos invalidos para testar validacoes (casos de erro)
produtoPrecoInvalido :: Produto
produtoPrecoInvalido = Produto 201 "Cabo USB" Informatica (-5.0) 10

produtoNomeVazio :: Produto
produtoNomeVazio = Produto 202 "" Casa 15.0 3

produtoStockNegativo :: Produto
produtoStockNegativo = Produto 203 "Caderno" Livros 4.0 (-2)

-- Encomendas normais
encomenda1 :: Encomenda
encomenda1 = Encomenda
    { encId      = 1
    , encCliente = "Joao Silva"
    , encItens   = [ ItemEncomenda 101 2   -- 2 * 25.0 = 50.0
                   , ItemEncomenda 102 1   -- 1 * 80.0 = 80.0 -> Total: 130.0
                   ]
    , encEstado  = Pendente
    , encValorPago = Nothing
    }

encomenda2 :: Encomenda
encomenda2 = Encomenda
    { encId      = 2
    , encCliente = "Maria Santos"
    , encItens   = [ ItemEncomenda 104 2   -- 2 * 22.5 = 45.0
                   ]
    , encEstado  = Paga
    , encValorPago = Just 45.0
    }

encomenda3 :: Encomenda
encomenda3 = Encomenda
    { encId      = 3
    , encCliente = "Carlos Pereira"
    , encItens   = [ ItemEncomenda 103 1   -- 1 * 30.0 = 30.0
                   ]
    , encEstado  = Enviada
    , encValorPago = Just 30.0
    }

-- Encomendas para testar casos limite e erros
encomendaSemStock :: Encomenda
encomendaSemStock = Encomenda
    { encId      = 4
    , encCliente = "Ana Costa"
    , encItens   = [ ItemEncomenda 105 3   -- Pede 3 mas so ha 1 em stock
                   ]
    , encEstado  = Pendente
    , encValorPago = Nothing
    }

encomendaProdutoInexistente :: Encomenda
encomendaProdutoInexistente = Encomenda
    { encId      = 5
    , encCliente = "Rui Alves"
    , encItens   = [ ItemEncomenda 999 1 ]
    , encEstado  = Pendente
    , encValorPago = Nothing
    }

encomendaVazia :: Encomenda
encomendaVazia = Encomenda
    { encId      = 6
    , encCliente = "Sofia Reis"
    , encItens   = []
    , encEstado  = Pendente
    , encValorPago = Nothing
    }

encomendasExemplo :: [Encomenda]
encomendasExemplo = [encomenda1, encomenda2, encomenda3]
