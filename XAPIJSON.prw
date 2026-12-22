#Include "totvs.ch"

// Quantidade de linhas acumuladas antes de despejar no SetResponse
#Define XAPI_FLUSH    500
// Teto de linhas por pagina quando a paginacao for usada
#Define XAPI_MAXPAGE  5000

/*/{Protheus.doc} XAPIJSON
Executa a query e escreve o resultado direto no response do WSRESTFUL,
gerando o JSON em texto e em blocos de XAPI_FLUSH linhas.

Alternativa a montar um JsonObject por linha dentro de um array e chamar
ToJson() no final, o que mantem em memoria ao mesmo tempo a arvore de
objetos, a string gerada e a copia enviada ao SetResponse.

Formato do retorno:
  - com linhas : {"Rows":[{...},{...}]}
  - sem linhas : cVazio (padrao "{}")

@type function
@author Joao Vitor Camargo
@since 02/10/2026
@param oRest,  object,    objeto do servico REST (self)
@param cQry,   character, query a executar
@param cAlias, character, alias de trabalho
@param aMap,   array,     { {cChave, cCampo, cTipo}, ... }
                          cTipo: C = AllTrim
                                 U = AllTrim + EncodeUTF8 (texto livre)
                                 N = valor sem tratamento (numero, texto sem trim, etc.)
                                 D = data no formato AAAA-MM-DD
@param cVazio, character, conteudo retornado quando a query nao trouxer linhas
@return logical, .T. se executou sem erro
/*/
User Function XAPIJSON(oRest, cQry, cAlias, aMap, cVazio)

    Local aPos    := {}
    Local cBuf    := ""
    Local nLin    := 0
    Local nI      := 0
    Local oErr    := Nil
    Local bOldErr := Nil
    Local lRet    := .T.

    Default cVazio := "{}"

    If Select(cAlias) <> 0
        (cAlias)->(DbCloseArea())
    EndIf

    bOldErr := ErrorBlock({|e| oErr := e, Break(e)})
    BEGIN SEQUENCE
        DbUseArea(.T., "TOPCONN", TcGenQry(,, cQry), cAlias, .F., .T.)

        // Posicao de cada campo calculada uma unica vez
        For nI := 1 To Len(aMap)
            AAdd(aPos, (cAlias)->(FieldPos(aMap[nI][2])))
            If aPos[nI] == 0
                UserException("Campo " + aMap[nI][2] + " nao retornado pela query")
            EndIf
        Next nI

        oRest:SetContentType("application/json")

        If (cAlias)->(Eof())
            oRest:SetResponse(cVazio)
        Else
            cBuf := '{"Rows":['
            While (cAlias)->(!Eof())
                If nLin > 0
                    cBuf += ","
                EndIf
                cBuf += xRow(cAlias, aMap, aPos)
                nLin++
                If nLin % XAPI_FLUSH == 0
                    oRest:SetResponse(cBuf)
                    cBuf := ""
                EndIf
                (cAlias)->(DbSkip())
            EndDo
            cBuf += "]}"
            oRest:SetResponse(cBuf)
        EndIf
    END SEQUENCE
    ErrorBlock(bOldErr)

    cBuf := ""
    aPos := {}
    If Select(cAlias) <> 0
        (cAlias)->(DbCloseArea())
    EndIf

    If oErr <> Nil
        SetRestFault(500, "Falha ao consultar os dados: " + AllTrim(oErr:Description))
        lRet := .F.
    EndIf

Return lRet


/*/{Protheus.doc} XAPIDATA
Valida um parametro de data recebido na URL antes de concatena-lo na query
(evita injecao de SQL). Aceita vazio ou ate 10 caracteres entre digitos, "-" e "/".

@type function
@author Joao Vitor Camargo
@since 02/10/2026
@param cData, character, valor recebido
@return logical, .T. se o valor pode ser usado na query
/*/
User Function XAPIDATA(cData)

    Local nI   := 0
    Local lRet := .T.

    If ValType(cData) <> "C"
        lRet := Empty(cData)
    ElseIf Len(AllTrim(cData)) > 10
        lRet := .F.
    Else
        For nI := 1 To Len(AllTrim(cData))
            If !(SubStr(AllTrim(cData), nI, 1) $ "0123456789-/")
                lRet := .F.
                Exit
            EndIf
        Next nI
    EndIf

Return lRet


/*/{Protheus.doc} XAPIPAGE
Monta a clausula de paginacao (SQL Server) a partir dos parametros opcionais
page e pageSize. Sem os parametros, devolve vazio e o comportamento nao muda.

@type function
@author Joao Vitor Camargo
@since 02/10/2026
@param cPage,     character, numero da pagina (a partir de 1)
@param cPageSize, character, linhas por pagina (maximo XAPI_MAXPAGE)
@param cOrder,    character, coluna de ordenacao (ex.: "R_E_C_N_O_")
@param cErro,     character, (referencia) mensagem de erro de validacao
@return character, clausula ORDER BY ... OFFSET ... FETCH ou vazio
/*/
User Function XAPIPAGE(cPage, cPageSize, cOrder, cErro)

    Local nPage     := 0
    Local nPageSize := 0
    Local cRet      := ""

    cErro := ""

    If !Empty(cPage) .Or. !Empty(cPageSize)
        If Empty(cPage)
            nPage := 1
        Else
            nPage := Int(Val(cValToChar(cPage)))
        EndIf
        If Empty(cPageSize)
            nPageSize := XAPI_MAXPAGE
        Else
            nPageSize := Int(Val(cValToChar(cPageSize)))
        EndIf

        If nPage < 1 .Or. nPageSize < 1
            cErro := "page e pageSize devem ser inteiros maiores que zero."
        Else
            nPageSize := Min(nPageSize, XAPI_MAXPAGE)
            cRet := " ORDER BY " + cOrder + " OFFSET " + cValToChar((nPage - 1) * nPageSize) + ;
                    " ROWS FETCH NEXT " + cValToChar(nPageSize) + " ROWS ONLY"
        EndIf
    EndIf

Return cRet


// Monta o objeto JSON da linha corrente como texto
Static Function xRow(cAlias, aMap, aPos)

    Local cRow := "{"
    Local xVal := Nil
    Local nI   := 0

    For nI := 1 To Len(aMap)
        If nI > 1
            cRow += ","
        EndIf
        xVal := (cAlias)->(FieldGet(aPos[nI]))
        cRow += '"' + aMap[nI][1] + '":'

        If aMap[nI][3] == "C" .And. ValType(xVal) == "C"
            cRow += '"' + xEsc(AllTrim(xVal)) + '"'
        ElseIf aMap[nI][3] == "U" .And. ValType(xVal) == "C"
            cRow += xUtf8(xVal)
        ElseIf aMap[nI][3] == "D"
            cRow += '"' + xEsc(xData(xVal)) + '"'
        Else
            cRow += xRaw(xVal)
        EndIf
    Next nI

    cRow += "}"

Return cRow


// Valor sem tratamento, serializado conforme o tipo
Static Function xRaw(xVal)

    Local cRet  := "null"
    Local cTipo := ValType(xVal)

    If cTipo == "C"
        cRet := '"' + xEsc(xVal) + '"'
    ElseIf cTipo == "N"
        cRet := cValToChar(xVal)
    ElseIf cTipo == "D"
        cRet := '"' + DToS(xVal) + '"'
    ElseIf cTipo == "L"
        If xVal
            cRet := "true"
        Else
            cRet := "false"
        EndIf
    EndIf

Return cRet


// Texto livre convertido para UTF-8
Static Function xUtf8(cVal)

    Local cTxt := EncodeUTF8(AllTrim(cVal), "cp1252")
    Local cHex := "0123456789abcdef"
    Local nI   := 0
    Local cRet := "null"

    If cTxt <> Nil
        cTxt := xEsc(cTxt)
        // Demais caracteres de controle, comuns em observacoes digitadas
        For nI := 0 To 31
            If Chr(nI) $ cTxt
                cTxt := StrTran(cTxt, Chr(nI), "\u00" + SubStr(cHex, Int(nI / 16) + 1, 1) + SubStr(cHex, (nI % 16) + 1, 1))
            EndIf
        Next nI
        cRet := '"' + cTxt + '"'
    EndIf

Return cRet


// Data no formato AAAA-MM-DD; data vazia retorna o conteudo sem formatar
Static Function xData(xVal)

    Local cData := ""

    If ValType(xVal) == "D"
        cData := DToS(xVal)
    ElseIf ValType(xVal) == "C"
        cData := xVal
    EndIf

    If !Empty(AllTrim(cData))
        cData := SubStr(cData, 1, 4) + "-" + SubStr(cData, 5, 2) + "-" + SubStr(cData, 7, 2)
    EndIf

Return cData


// Escapa os caracteres obrigatorios do JSON
Static Function xEsc(cTxt)

    If "\" $ cTxt
        cTxt := StrTran(cTxt, "\", "\\")
    EndIf
    If '"' $ cTxt
        cTxt := StrTran(cTxt, '"', '\"')
    EndIf
    If Chr(13) $ cTxt
        cTxt := StrTran(cTxt, Chr(13), "\r")
    EndIf
    If Chr(10) $ cTxt
        cTxt := StrTran(cTxt, Chr(10), "\n")
    EndIf
    If Chr(9) $ cTxt
        cTxt := StrTran(cTxt, Chr(9), "\t")
    EndIf

Return cTxt
