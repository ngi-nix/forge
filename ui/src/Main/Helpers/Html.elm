module Main.Helpers.Html exposing (..)

import Html exposing (Attribute, Html, button, col, colgroup, details, div, node, summary, table, tbody, td, text, th, thead, tr)
import Html.Attributes exposing (attribute, class, classList, scope, style)
import Html.Events exposing (stopPropagationOn)
import Json.Decode
import Main.Config.App exposing (AppRuntime, showAppRuntime, showAppRuntimeDescription)
import Main.Icons exposing (iconCopy, iconDownload)
import Main.Update.Types exposing (..)


viewRuntimeBadge : AppRuntime -> Html Update
viewRuntimeBadge runtime =
    Html.span [ class "has-tooltip d-inline-block me-1", stopPropagationOn "click" (Json.Decode.succeed ( Update_NoOp, True )) ]
        (viewRuntimeBadgeContent (showAppRuntimeDescription runtime) runtime)


{-| Runtime badge which is a link, with `attributes` of the link.
-}
viewRuntimeLink : List (Attribute Update) -> String -> AppRuntime -> Html Update
viewRuntimeLink attributes tooltip runtime =
    Html.a (class "has-tooltip d-inline-block me-1 text-decoration-none" :: attributes)
        (viewRuntimeBadgeContent tooltip runtime)


viewRuntimeBadgeContent : String -> AppRuntime -> List (Html Update)
viewRuntimeBadgeContent tooltip runtime =
    [ Html.span [ class "badge rounded-pill bg-primary-subtle text-primary-emphasis border border-primary-subtle" ] [ Html.text (showAppRuntime runtime |> String.toLower) ]
    , div [ class "tooltip bs-tooltip-top", attribute "role" "tooltip" ]
        [ div [ class "tooltip-inner" ] [ Html.text tooltip ]
        ]
    ]


viewBrokenBadge : Html Update
viewBrokenBadge =
    viewStatusBadge
        "bg-danger-subtle text-danger-emphasis border-danger-subtle"
        "broken"
        "Package, application, or one of their dependencies are broken."


viewUnfreeBadge : Html Update
viewUnfreeBadge =
    viewStatusBadge
        "bg-warning-subtle text-warning-emphasis border-warning-subtle"
        "unfree"
        "Package, application, or one of their dependencies are unfree."


viewStatusBadge : String -> String -> String -> Html Update
viewStatusBadge colorClasses label description =
    Html.span [ class "has-tooltip d-inline-block me-1", stopPropagationOn "click" (Json.Decode.succeed ( Update_NoOp, True )) ]
        [ Html.span [ class ("badge rounded-pill border " ++ colorClasses) ] [ Html.text label ]
        , div [ class "tooltip bs-tooltip-top", attribute "role" "tooltip" ]
            [ div [ class "tooltip-inner" ] [ Html.text description ]
            ]
        ]


mdResolveLangCodeAlias : String -> String
mdResolveLangCodeAlias lang =
    case lang of
        "python3" ->
            "python"

        "py" ->
            "python"

        -- sparql is not sql but we don't need to bring in https://github.com/redmer/highlightjs-sparql
        -- for a single line in qlever app where sql highlighting works fine
        "sparql" ->
            "sql"

        "livemd" ->
            "markdown"

        "md" ->
            "markdown"

        any ->
            any


type alias FileTag =
    { language : String
    , filename : Maybe String
    }


defaultLanguage : String -> String
defaultLanguage lang =
    if String.isEmpty lang then
        "txt"

    else
        lang


extractExtension : String -> String
extractExtension filename =
    filename
        |> String.split "."
        |> List.reverse
        |> List.head
        |> Maybe.withDefault ""
        |> defaultLanguage


toOptionalString : String -> Maybe String
toOptionalString str =
    if String.isEmpty str then
        Nothing

    else
        Just str


{-| Parse language info strings and extract class.

See: <https://developer.mozilla.org/en-US/docs/MDN/Writing_guidelines/Howto/Markdown_in_MDN#additional_classes_info_strings>

-}
parseLanguageClass : String -> Maybe FileTag
parseLanguageClass tag =
    case String.split " " tag of
        [ "file" ] ->
            Just { language = "txt", filename = Nothing }

        [ filenameParts, "file" ] ->
            if String.contains "." filenameParts then
                Just
                    { language = extractExtension filenameParts
                    , filename = Just filenameParts
                    }

            else
                Just
                    { language = defaultLanguage filenameParts
                    , filename = Nothing
                    }

        language :: "file" :: filenameParts ->
            Just
                { language = defaultLanguage language
                , filename = toOptionalString (String.join ":" filenameParts)
                }

        _ ->
            Nothing


type alias CodeBlock =
    { body : String
    , language : Maybe String
    }


plainCodeBlock : String -> Html Update
plainCodeBlock content =
    codeBlock
        { body = content
        , language = Nothing
        }


nixCodeBlock : String -> Html Update
nixCodeBlock content =
    codeBlock
        { body = content
        , language = Just "nix"
        }


bashCodeBlock : String -> Html Update
bashCodeBlock content =
    codeBlock
        { body = content
        , language = Just "bash"
        }


codeBlock : CodeBlock -> Html Update
codeBlock body =
    let
        rawLang =
            Maybe.withDefault "" body.language

        fileTag =
            parseLanguageClass rawLang

        highlightLang =
            fileTag
                |> Maybe.map .language
                |> Maybe.withDefault rawLang
                |> mdResolveLangCodeAlias

        codeNode =
            node "highlightjs-code"
                [ attribute "language" highlightLang
                , attribute "body" body.body
                ]
                []

        copyBtn =
            button
                [ class "button copy"
                , onClick (Update_CopyToClipboard body.body)
                ]
                [ iconCopy ]

        downloadBtn filename =
            button
                [ class "button download"
                , onClick (Update_DownloadFile { filename = filename, content = body.body })
                ]
                [ iconDownload ]

        -- Shared flex container to keep buttons aligned without overlapping
        actionContainer buttons =
            div
                [ class "position-absolute top-0 end-0 m-2 d-flex gap-2"
                , style "z-index" "10"
                ]
                buttons
    in
    case fileTag of
        Just { filename } ->
            let
                name =
                    Maybe.withDefault "file.txt" filename
            in
            details [ class "markdown-content" ]
                [ summary [ class "file-summary" ] [ text name ]
                , div [ class "position-relative" ]
                    [ actionContainer [ downloadBtn name, copyBtn ]
                    , codeNode
                    ]
                ]

        Nothing ->
            div [ class "markdown-content position-relative" ]
                [ actionContainer [ copyBtn ]
                , codeNode
                ]


{-| `onClick` is like `Html.Events.onClick`
but prevents default action on internal links to avoid full page reloads.

The name conflicts on purpose to prevent accidental use of `Html.Events.onClick`.

Documentation: <https://github.com/mpizenberg/elm-url-navigation-port?tab=readme-ov-file#link-clicks>

-}
onClick : update -> Attribute update
onClick update =
    Html.Events.preventDefaultOn "click"
        (Json.Decode.succeed ( update, True ))


{-| `onPlainClick` is like `onClick`, but only for a click of the main button without a modifier key.
Other clicks keep their default action, for example to open a link in a new tab.
-}
onPlainClick : update -> Attribute update
onPlainClick update =
    Html.Events.preventDefaultOn "click"
        (Json.Decode.map5
            (\mouseButton ctrl meta shift alt -> mouseButton == 0 && not (ctrl || meta || shift || alt))
            (Json.Decode.field "button" Json.Decode.int)
            (Json.Decode.field "ctrlKey" Json.Decode.bool)
            (Json.Decode.field "metaKey" Json.Decode.bool)
            (Json.Decode.field "shiftKey" Json.Decode.bool)
            (Json.Decode.field "altKey" Json.Decode.bool)
            |> Json.Decode.andThen
                (\plain ->
                    if plain then
                        Json.Decode.succeed ( update, True )

                    else
                        Json.Decode.fail "Not a plain click"
                )
        )


{-| Send `update` on a click, and stop the click event from bubbling up to a parent element.
Use this on elements nested inside an `onClick` parent, for example external links with `Update_NoOp`.
-}
onClickStopPropagation : update -> Attribute update
onClickStopPropagation update =
    Html.Events.custom "click"
        (Json.Decode.succeed
            { message = update
            , stopPropagation = True
            , preventDefault = False
            }
        )


{-| Table of `rows` of cells, one cell for each of `columns`. Cells of columns
with `breakText` break long words (eg. names).
-}
viewTable : String -> List { header : String, width : String, breakText : Bool } -> List (List (Html msg)) -> Html msg
viewTable tableClass columns rows =
    let
        lastIndex =
            List.length rows - 1
    in
    div [ class "table-responsive" ]
        [ table [ class ("table table-sm align-middle " ++ tableClass), style "table-layout" "fixed" ]
            [ colgroup [] (columns |> List.map (\column -> col [ style "width" column.width ] []))
            , thead [] [ tr [] (columns |> List.map (\column -> th [ scope "col" ] [ text column.header ])) ]
            , tbody []
                (rows
                    |> List.indexedMap
                        (\index cells ->
                            tr []
                                (List.map2
                                    (\column cell ->
                                        td
                                            [ classList
                                                [ ( "text-break", column.breakText )

                                                -- Without the bottom border of the last row, which would be
                                                -- a second line above the separator of the next section.
                                                , ( "border-bottom-0", index == lastIndex )
                                                ]
                                            ]
                                            [ cell ]
                                    )
                                    columns
                                    cells
                                )
                        )
                )
            ]
        ]
