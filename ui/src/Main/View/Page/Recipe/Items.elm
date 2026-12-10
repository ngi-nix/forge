module Main.View.Page.Recipe.Items exposing (..)

import Html exposing (Html, a, code, div, h5, span, text)
import Html.Attributes exposing (attribute, class, classList, href, id, style)
import Main.Config exposing (..)
import Main.Config.App exposing (..)
import Main.Helpers.Html exposing (..)
import Main.Helpers.Markdown as Markdown
import Main.Helpers.Nix exposing (..)
import Main.Icons exposing (..)
import Main.Model exposing (..)
import Main.Model.Page exposing (..)
import Main.Model.Preferences exposing (..)
import Main.Model.Route exposing (..)
import Main.Update exposing (..)
import Main.Update.Route.Recipe exposing (..)
import Main.Update.Types exposing (..)
import Main.View.Nix exposing (..)
import Main.View.Page.App exposing (..)
import Main.View.Pagination exposing (..)


viewPageRecipeOptionsItem : Model -> PageRecipeOptions -> ( NixAttrPath, NixModuleOption ) -> Html Update
viewPageRecipeOptionsItem _ page ( optionPath, option ) =
    let
        routeRecipeOptions =
            page.pageRecipeOptions_route

        optionName =
            optionPath |> joinNixAttrPath

        routeItem =
            Route_RecipeOptions
                { routeRecipeOptions
                    | routeRecipeOptions_focus = Just <| RouteRecipeOptionsFocus_Option optionPath
                }

        readOnly =
            option.nixModuleOption_readOnly
    in
    div
        [ class "list-item list-group-item list-group-item-action flex-column align-items-start position-relative"
        , classList [ ( "option-read-only-border", readOnly ) ]
        , attribute "data-testid" "option-result"
        , id optionName
        , onClick (Update_Route routeItem)
        , style "cursor" "pointer"
        ]
        [ div
            [ class "d-flex w-100 justify-content-between"
            ]
            [ h5
                [ class "mb-1"
                ]
                [ a
                    [ href (routeItem |> routeToString)
                    , class "text-decoration-none"
                    , onClick (Update_Route routeItem)
                    , attribute "draggable" "false"
                    ]
                    [ code [ class "option-name" ] [ text optionName ] ]
                , if readOnly then
                    span [ class "badge rounded-pill fw-normal option-read-only-badge ms-2" ]
                        [ text "read-only" ]

                  else
                    text ""
                ]
            ]
        , div []
            [ span [ class "fw-bold" ] [ text "Type: " ]
            , code [ class "option-type" ] [ text option.nixModuleOption_type ]
            ]
        , case option.nixModuleOption_default of
            Nothing ->
                div [] []

            Just nixLitExpr ->
                div []
                    [ span [ class "fw-bold" ] [ text "Default: " ]
                    , nixLitExpr |> viewNixLiteralExpression
                    ]
        , div []
            [ span [ class "fw-bold" ] [ text "Description: " ]
            , div []
                [ option.nixModuleOption_description
                    |> Markdown.render
                ]
            ]
        , case option.nixModuleOption_example of
            Nothing ->
                div [] []

            Just nixLitExpr ->
                div []
                    [ span [ class "fw-bold" ] [ text "Example:" ]
                    , if String.contains "\n" nixLitExpr.nixLiteralExpression_text then
                        div [] [ nixLitExpr |> viewNixLiteralExpression ]

                      else
                        span [] [ text " ", nixLitExpr |> viewNixLiteralExpression ]
                    ]
        ]
