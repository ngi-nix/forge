module Main.View exposing (..)

import Dict
import Html exposing (Html, a, button, div, footer, header, hr, img, input, li, main_, section, span, text, ul)
import Html.Attributes exposing (alt, attribute, class, href, id, placeholder, rel, src, style, target, title, type_, value)
import Html.Events exposing (onBlur, onFocus, onInput, preventDefaultOn)
import Json.Decode as Decode
import Main.Config exposing (..)
import Main.Config.App exposing (..)
import Main.Helpers.Html exposing (..)
import Main.Helpers.Nix exposing (..)
import Main.Icons exposing (..)
import Main.Model exposing (..)
import Main.Model.Page exposing (..)
import Main.Model.Preferences exposing (..)
import Main.Model.Route exposing (..)
import Main.Subscriptions exposing (decodeEscapeKey)
import Main.Update exposing (..)
import Main.Update.Types exposing (..)
import Main.View.Error exposing (..)
import Main.View.Page exposing (..)
import Main.View.Page.App exposing (..)
import Main.View.Page.Apps exposing (..)
import Main.View.Page.Pkgs exposing (..)
import Main.View.Page.Recipe exposing (..)


view : Model -> Html Update
view model =
    div
        [ class "min-vh-100 container d-flex flex-column" ]
        [ header
            [ class "py-3" ]
            [ div
                [ class "d-flex align-items-center gap-2 gap-md-3" ]
                [ viewTitle model.model_searchFocused
                , div [ class "flex-grow-1" ]
                    [ viewSearchInput model ]
                , div
                    [ class "d-none d-md-flex align-items-center gap-4" ]
                    [ viewPagePkgsLink
                    , viewPageRecipeOptionsLink Layout_Desktop
                    , viewDocsLink
                    , viewThemeToggle model
                    ]
                , button
                    [ class "navbar-toggler d-md-none border-0 p-1"
                    , type_ "button"
                    , attribute "data-testid" "navbar-toggler"
                    , attribute "aria-expanded"
                        (if model.model_navbarExpanded then
                            "true"

                         else
                            "false"
                        )
                    , onClick Update_ToggleNavBar
                    ]
                    [ iconList [ "navbar-toggler-icon" ]
                    ]
                ]
            , div
                [ class "collapse d-md-none mt-3"
                , class
                    (if model.model_navbarExpanded then
                        " show"

                     else
                        ""
                    )
                ]
                [ div
                    [ class "card card-body bg-body-tertiary shadow-sm" ]
                    [ ul [ class "nav flex-column gap-2" ]
                        [ li [ class "nav-item" ] [ viewPagePkgsLink ]
                        , li [ class "nav-item" ] [ viewPageRecipeOptionsLink Layout_Mobile ]
                        , li [ class "nav-item" ] [ viewDocsLink ]
                        , li [ class "nav-item mt-2 pt-2 border-top" ] [ viewThemeToggle model ]
                        ]
                    ]
                ]
            ]
        , viewErrors model
        , main_
            [ class "flex-grow-1" ]
            [ section [] [ viewPage model ] ]
        , footer
            [ class "mt-3 py-3 border-top d-flex flex-column gap-3" ]
            [ viewPoweredBy model
            , hr [ class "my-0 opacity-25" ] []
            , viewContactLinks model
            ]
        ]


viewTitle : Bool -> Html Update
viewTitle searchFocused =
    let
        onClickRoute =
            Route_Apps defaultRouteApps
    in
    a
        [ href (onClickRoute |> routeToString)
        , class "d-flex align-items-center m-0"
        , style "color" "inherit"
        , style "text-decoration" "none"
        , style "cursor" "pointer"
        , style "font-size" "1.5rem"
        , style "gap" ".5rem"
        , onClick (Update_Route onClickRoute)
        ]
        [ img
            [ src "favicon.svg"
            , class "brand-logo-responsive"
            ]
            []
        , span
            [ class "brand-text fw-bold"
            , class
                (if searchFocused then
                    " d-none d-md-block"

                 else
                    ""
                )
            ]
            [ text "NGI Forge" ]
        ]


{-| Note: Docs is not an elm route
-}
viewDocsLink : Html Update
viewDocsLink =
    a
        [ href "docs"
        , target "_blank"
        , style "color" "inherit"
        , style "text-decoration" "none"
        , style "cursor" "pointer"
        , class "nav-link px-0 fw-bold"
        ]
        [ text "Docs" ]


viewSearchInput : Model -> Html Update
viewSearchInput model =
    let
        searchIn count noun =
            "Search in "
                ++ String.fromInt count
                ++ " "
                ++ noun
                ++ (if count == 1 then
                        ""

                    else
                        "s"
                   )
    in
    div
        [ class "name position-relative flex-grow-1"
        , style "max-width" "600px"
        , style "display" "flex"
        , style "justify-content" "between"
        , style "align-items" "center"
        ]
        [ div
            [ class "position-absolute top-50 start-0 translate-middle-y text-secondary"
            , style "pointer-events" "none"
            , style "margin-left" "1.2rem"
            ]
            [ iconSearch ]
        , input
            [ class "form-control bg-transparent"
            , style "padding-left" "2.5rem"
            , style "padding-top" "0.5rem"
            , style "border-radius" "30px"
            , type_ "search"
            , placeholder <|
                case model.model_page of
                    Page_App _ ->
                        searchIn (Dict.size model.model_config.config_apps) "application"

                    Page_Apps pageApps ->
                        searchIn
                            (Dict.filter
                                (\_ app ->
                                    appInCategory pageApps.pageApps_route.routeApps_category app
                                        && appHasType pageApps.pageApps_route.routeApps_type app
                                )
                                model.model_config.config_apps
                                |> Dict.size
                            )
                            "application"

                    Page_Pkgs _ ->
                        searchIn (Dict.size model.model_config.config_pkgs) "package"

                    Page_RecipeOptions page ->
                        "Search options"
                            ++ (case page.pageRecipeOptions_route.routeRecipeOptions_scope of
                                    [] ->
                                        ""

                                    scope ->
                                        " in " ++ joinNixAttrPath scope
                               )
            , value model.model_search
            , id "main-search-bar"
            , attribute "data-testid" "main-search-bar"
            , onInput (\pattern -> Update_Search pattern)
            , onFocus (Update_SearchFocus True)
            , onBlur (Update_SearchFocus False)
            , preventDefaultOn "keydown"
                (decodeEscapeKey
                    |> Decode.map (\_ -> ( Update_Search "", True ))
                )
            ]
            []
        ]


viewThemeToggle : Model -> Html Update
viewThemeToggle model =
    span
        [ class "nav-item"
        , style "cursor" "pointer"
        , title "Toggle theme"
        , attribute "aria-label" "Toggle theme"
        , attribute "data-testid" "theme-toggle-btn"
        , onClick Update_CycleTheme
        ]
        [ case model.model_preferences.preferences_theme of
            PreferencesTheme_Dark ->
                iconMoonStarsFill

            PreferencesTheme_Light ->
                iconSunFill
        ]


viewPoweredBy : Model -> Html update
viewPoweredBy model =
    div
        [ class "text-secondary d-flex flex-column flex-md-row justify-content-center align-items-center gap-4 gap-md-5 text-center text-md-start"
        , style "font-size" "0.85em"
        ]
        [ div [ class "d-flex flex-column gap-1" ]
            [ span [ class "d-flex align-items-center gap-2" ]
                [ iconLightningChargeFill
                , span []
                    [ text "Powered by "
                    , a [ href "https://nixos.org", target "_blank" ] [ text "Nix" ]
                    , text ", "
                    , a
                        [ href "https://github.com/NixOS/nixpkgs"
                        , target "_blank"
                        ]
                        [ text "Nixpkgs" ]
                    , text " & "
                    , a [ href "https://elm-lang.org", target "_blank" ] [ text "Elm" ]
                    , text "."
                    ]
                ]
            , span [ class "d-flex align-items-center gap-2" ]
                [ iconPeopleFill
                , span []
                    [ text "Developed by "
                    , a
                        [ href "https://nixos.org/community/teams/ngi/"
                        , target "_blank"
                        ]
                        [ text "Nix@NGI team" ]
                    , text "."
                    ]
                ]
            , span [ class "d-flex align-items-center gap-2" ]
                [ iconHexagonFill
                , span []
                    [ text "Hex icons by "
                    , a [ href "https://nlnet.nl/gallery/hex.html", target "_blank" ] [ text "NLnet" ]
                    , text " & "
                    , a [ href "https://social.lnrs.org/@hex", target "_blank" ] [ text "Gust" ]
                    , text "."
                    ]
                ]
            ]
        , div [ class "d-flex flex-column gap-1" ]
            [ span [ class "d-flex align-items-center gap-2" ]
                [ iconGit
                , span []
                    [ text "Collaborate on "
                    , a
                        [ href (model.model_config.config_repository |> showNixUrl)
                        , target "_blank"
                        ]
                        [ text (model.model_config.config_repository |> showGithubRepoSlug) ]
                    , text "."
                    ]
                ]
            , span [ class "d-flex align-items-center gap-2" ]
                [ iconTagFill
                , span []
                    [ text "Version "
                    , a
                        [ href ((model.model_config.config_repository |> showNixUrl) ++ "/tree/" ++ commit)
                        , target "_blank"
                        ]
                        [ text shortCommit ]
                    , text "."
                    ]
                ]
            ]
        , div [ class "d-flex align-items-center" ]
            [ a [ href "https://offen.ngi.nixos.org/auditorium", target "_blank" ]
                [ img
                    [ alt "Fair web analytics Access your data"
                    , src "https://offen.ngi.nixos.org/user-access-widget-box-en.svg"
                    ]
                    []
                ]
            ]
        ]


viewContactLinks : Model -> Html update
viewContactLinks model =
    div
        [ class "text-secondary d-flex flex-wrap justify-content-center align-items-center gap-3 text-center"
        , style "font-size" "0.85em"
        ]
        [ span [ class "my-auto fw-semibold" ] [ text "Connect with us:" ]
        , div [ class "my-auto d-flex align-items-center gap-3" ]
            [ a
                [ href "https://matrix.to/#/#ngi-forge:matrix.org"
                , target "_blank"
                , attribute "aria-label" "Connect with us on Matrix"
                , title "Matrix"
                , style "color" "inherit"
                ]
                [ iconMatrix ]
            , a
                [ href "https://discourse.nixos.org/c/dev/ngi-zero/45"
                , target "_blank"
                , attribute "aria-label" "Connect with us on Discourse"
                , title "Discourse"
                , style "color" "inherit"
                ]
                [ iconDiscourse ]
            , a
                [ href "https://mastodon.social/@ngiforge"
                , target "_blank"
                , rel "me"
                , attribute "aria-label" "Connect with us on Mastodon"
                , title "Mastodon"
                , style "color" "inherit"
                ]
                [ iconMastodon ]
            , a
                [ href "https://github.com/orgs/ngi-nix/discussions"
                , target "_blank"
                , attribute "aria-label" "Connect with us on GitHub Discussions"
                , title "GitHub Discussions"
                , style "color" "inherit"
                ]
                [ iconGitHub ]
            , a
                [ href "mailto:ngi@nixos.org"
                , target "_blank"
                , attribute "aria-label" "Connect with us over Email"
                , title "Email"
                , style "color" "inherit"
                ]
                [ iconEmail ]
            ]
        ]
