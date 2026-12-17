module Main.View.Page.App.Run exposing (..)

import Dict
import Html exposing (Html, a, br, button, code, col, colgroup, details, div, h5, hr, li, p, small, span, summary, table, tbody, td, text, th, thead, tr, ul)
import Html.Attributes exposing (attribute, class, href, id, scope, style, tabindex, target, title)
import Html.Events exposing (stopPropagationOn)
import Json.Decode as Decode
import Main.Config exposing (..)
import Main.Config.App exposing (..)
import Main.Helpers.GfmAlert exposing (..)
import Main.Helpers.Html exposing (..)
import Main.Helpers.Nix exposing (..)
import Main.Icons exposing (..)
import Main.Model exposing (..)
import Main.Model.Page exposing (..)
import Main.Model.Preferences exposing (..)
import Main.Model.Route exposing (..)
import Main.Update exposing (..)
import Main.Update.Types exposing (..)


viewPageAppRun : Model -> PageApp -> Html Update
viewPageAppRun model pageApp =
    let
        routeApp =
            pageApp.pageApp_route

        onClickRoute =
            Route_App { routeApp | routeApp_runShown = False }
    in
    if not pageApp.pageApp_route.routeApp_runShown then
        text ""

    else
        div []
            [ div
                [ class "modal show"
                , style "display" "block"
                , attribute "data-testid" "run-modal-container"
                , tabindex -1
                , style "background-color" "rgba(0,0,0,0.5)"
                , onClick (Update_RouteWithoutHistory onClickRoute)
                ]
                [ div
                    [ class "modal-dialog modal-lm-custom"
                    , stopPropagationOn "click" (Decode.succeed ( Update_NoOp, True ))
                    ]
                    [ div [ class "modal-content" ]
                        [ div [ class "modal-header" ]
                            [ h5 [ class "modal-title" ] [ text pageApp.pageApp_app.app_displayName ]
                            , button
                                [ class "btn-close"
                                , attribute "data-testid" "close-modal-button"
                                , onClick (Update_RouteWithoutHistory onClickRoute)
                                ]
                                []
                            ]
                        , div [ class "modal-body" ]
                            [ viewPageAppRunRuntimes model pageApp
                            , div [ class "tab-content mb-5 p-3 border rounded" ]
                                [ viewPageAppRunInstructions model pageApp ]
                            ]
                        ]
                    ]
                ]
            ]


viewPageAppRunRuntimes : Model -> PageApp -> Html Update
viewPageAppRunRuntimes model pageApp =
    ul [ class "nav nav-pills mb-4" ]
        (pageApp.pageApp_app
            |> listAppRuntimeAvailable
            |> List.map (viewPageAppRunRuntime model pageApp)
        )


viewPageAppRunRuntime : Model -> PageApp -> AppRuntime -> Html Update
viewPageAppRunRuntime _ pageApp appRuntime =
    li [ class "nav-item" ]
        [ a
            [ class
                ([ "nav-link"
                 , if Just appRuntime == pageApp.pageApp_runtime then
                    "active"

                   else
                    ""
                 ]
                    |> String.join " "
                )
            , style "cursor" "pointer"
            , style "border" "none"
            , attribute "role" "tab"
            , id <| "run-" ++ showAppRuntimeId appRuntime
            , let
                route =
                    pageApp.pageApp_route
              in
              onClick (Update_RouteWithoutHistory (Route_App { route | routeApp_runRuntime = Just appRuntime }))
            ]
            [ span [ class "fw-bold" ] [ text <| showAppRuntime appRuntime ]
            ]
        ]


viewPageAppRunInstructions : Model -> PageApp -> Html Update
viewPageAppRunInstructions model pageApp =
    div [] <|
        case pageApp.pageApp_runtime of
            Nothing ->
                []

            Just appRuntime ->
                [ viewPageAppRunNixInstall model pageApp
                , hr [] []
                , div [ class "d-flex justify-content-end align-items-center mb-2" ]
                    [ a
                        [ href ("docs/manuals/contributor/how_to/app_recipe.html#" ++ showAppRuntimeId appRuntime ++ "-runtime")
                        , class "d-flex align-items-center gap-1 text-decoration-none"
                        , target "_blank"
                        , title "Runtime Documentation"
                        ]
                        [ iconBookHalf
                        , text "Docs"
                        ]
                    ]
                , case appRuntime of
                    AppRuntime_Program ->
                        if pageApp.pageApp_app.app_programs.appPrograms_runtimes.appProgramsRuntimes_program.enable then
                            viewPageAppRunProgram model pageApp

                        else
                            text ""

                    AppRuntime_Shell ->
                        if pageApp.pageApp_app.app_programs.appPrograms_runtimes.appProgramsRuntimes_shell.enable then
                            viewPageAppRunShell model pageApp

                        else
                            text ""

                    AppRuntime_Container ->
                        if pageApp.pageApp_app.app_services.appServices_runtimes.appServicesRuntimes_container.enable then
                            viewPageAppRunContainer model pageApp

                        else
                            text ""

                    AppRuntime_NixOS ->
                        if pageApp.pageApp_app.app_services.appServices_runtimes.appServicesRuntimes_nixos.enable then
                            viewPageAppRunNixOS model pageApp

                        else
                            text ""
                ]


viewPageAppRunNixInstall : Model -> PageApp -> Html Update
viewPageAppRunNixInstall _ _ =
    div [ class "accordion" ]
        [ details [ class "accordion-item" ]
            [ summary [ class "accordion-button accordion-header fw-bold" ]
                [ text "Install Nix" ]
            , div [ class "accordion-body" ]
                [ p [ class "mb-1" ]
                    [ text "1. Install Nix "
                    , a [ href "https://github.com/NixOS/nix-installer#nix-installer", target "_blank" ]
                        [ text "(learn more about this installer)." ]
                    ]
                , bashCodeBlock "curl -sSfL https://artifacts.nixos.org/nix-installer | sh -s -- install --enable-flakes"
                , small [ class "mb-1" ]
                    [ text "to uninstall, run:" ]
                , bashCodeBlock "/nix/nix-installer uninstall"
                , p [ class "mt-3 mb-1" ]
                    [ text "2. Accept binaries pre-built by NGI Forge (optional, highly recommended) " ]
                , bashCodeBlock "export NIX_CONFIG=\"accept-flake-config = true\""
                ]
            ]
        ]


viewPageAppRunProgram : Model -> PageApp -> Html Update
viewPageAppRunProgram model pageApp =
    div []
        [ p [ style "margin-bottom" "0em" ]
            [ text "Launch the program" ]
        , br [] []
        , bashCodeBlock (showAppCommand model pageApp.pageApp_app "run" "program")
        , viewPageAppRunParameters model pageApp "run" "program"
        ]


viewPageAppRunShell : Model -> PageApp -> Html Update
viewPageAppRunShell model pageApp =
    div []
        [ p [ style "margin-bottom" "0em" ]
            [ text "Enter a shell environment with CLI or GUI programs available" ]
        , br [] []
        , bashCodeBlock (showAppCommand model pageApp.pageApp_app "shell" "")
        , viewPageAppRunParameters model pageApp "shell" ""
        ]


viewPageAppRunContainer : Model -> PageApp -> Html Update
viewPageAppRunContainer model pageApp =
    div []
        [ p [ style "margin-bottom" "0em" ] [ text "Run application services in OCI containers" ]
        , br [] []
        , bashCodeBlock (showAppCommand model pageApp.pageApp_app "run" "container")
        , viewPageAppRunParameters model pageApp "run" "container"
        , viewPageAppRunSecrets pageApp
        ]


{-| Instructions to `command` (eg. `run`) the `output` of the app
(eg. `container`, or `""` for the app itself) with its parameters changed,
if the app has parameters.
-}
viewPageAppRunParameters : Model -> PageApp -> String -> String -> Html Update
viewPageAppRunParameters model pageApp command output =
    let
        app =
            pageApp.pageApp_app
    in
    if Dict.isEmpty app.app_parameters then
        text ""

    else
        div []
            [ hr [] []
            , details []
                [ summary [] [ text "Run with customized parameters" ]
                , br [] []
                , bashCodeBlock <|
                    String.join " " <|
                        String.concat
                            [ "nix run "
                            , showForgeInputFlakes model
                            , "#forge -- "
                            , command
                            , " "
                            , app.app_name
                            , if String.isEmpty output then
                                ""

                              else
                                "." ++ output
                            ]
                            :: (app.app_parameters
                                    |> Dict.toList
                                    |> List.map (\( name, parameter ) -> "--set " ++ shellQuote (name ++ "=" ++ parameter.appParameter_value))
                               )
                            ++ (if app.app_unfree then
                                    [ "--allow-unfree" ]

                                else
                                    []
                               )
                , p [ class "mt-3 mb-1" ] [ text "Parameters:" ]
                , viewNameDescriptionDefaultTable "mb-0"
                    (app.app_parameters
                        |> Dict.toList
                        |> List.map
                            (\( name, parameter ) ->
                                { name = name
                                , description = parameter.appParameter_description
                                , default = parameter.appParameter_value
                                }
                            )
                    )
                ]
            ]


{-| The secrets of the app with their insecure default values,
if the app has secrets.
-}
viewPageAppRunSecrets : PageApp -> Html Update
viewPageAppRunSecrets pageApp =
    case listAppSecrets pageApp.pageApp_app of
        [] ->
            text ""

        secrets ->
            div []
                [ hr [] []
                , details []
                    [ summary [] [ text "Secrets" ]
                    , div [ class "mt-2" ]
                        [ viewNameDescriptionDefaultTable ""
                            (secrets
                                |> List.map
                                    (\( componentName, secretName, secret ) ->
                                        { name = componentName ++ "." ++ secretName
                                        , description = secret.appSecret_description
                                        , default = secret.appSecret_value
                                        }
                                    )
                            )
                        ]
                    , div [ class "mt-3" ]
                        [ viewGfmAlert NoteAlert
                            [ p [ class "mb-1" ]
                                [ text "Default secrets are insecure and used only for evaluation." ]
                            ]
                        ]
                    ]
                ]


{-| Quote the argument for the shell, if needed.
-}
shellQuote : String -> String
shellQuote argument =
    if String.all (\c -> Char.isAlphaNum c || String.contains (String.fromChar c) "-_=.,:/@%+") argument then
        argument

    else
        "'" ++ String.replace "'" "'\\''" argument ++ "'"


viewPageAppRunNixOS : Model -> PageApp -> Html Update
viewPageAppRunNixOS model pageApp =
    div []
        [ p [ style "margin-bottom" "0em" ] [ text "Run application services in a NixOS VM" ]
        , br [] []
        , bashCodeBlock (showAppCommand model pageApp.pageApp_app "run" "vm")
        , viewPageAppRunParameters model pageApp "run" "vm"
        , viewPageAppRunSecrets pageApp
        ]


{-| Flake reference of the Forge repository.

When the UI is served from localhost (eg. by the development server),
the commands are run from the local repository checkout.

-}
showForgeInputFlakes : Model -> String
showForgeInputFlakes model =
    if model.model_isLocalhost then
        "."

    else
        String.concat
            [ model.model_config.config_repository
            , case commit of
                "master" ->
                    ""

                _ ->
                    "/" ++ shortCommit
            ]


showForgeInputFlakesLatest : Model -> String
showForgeInputFlakesLatest model =
    String.concat
        [ model.model_config.config_repository
        , "/master"
        ]


{-| Command to `command` (eg. `run`) the `output` of the app (eg. `program`,
or `""` for the app itself). Unfree apps are run by `forge` command, with
unfree packages allowed.
-}
showAppCommand : Model -> App -> String -> String -> String
showAppCommand model app command output =
    let
        outputSuffix =
            if String.isEmpty output then
                ""

            else
                "." ++ output
    in
    if app.app_unfree then
        String.concat
            [ "nix run "
            , showForgeInputFlakes model
            , "#forge -- "
            , command
            , " "
            , app.app_name
            , outputSuffix
            , " --allow-unfree"
            ]

    else
        String.concat
            [ "nix "
            , command
            , " "
            , showForgeInputFlakes model
            , "#"
            , app.app_outputName
            , outputSuffix
            ]


{-| Table of names, descriptions and default values, of the parameters or of the
secrets. Both tables have the same column widths, so that they are aligned.
-}
viewNameDescriptionDefaultTable : String -> List { name : String, description : String, default : String } -> Html Update
viewNameDescriptionDefaultTable tableClass rows =
    div [ class "table-responsive" ]
        [ table [ class ("table table-sm align-middle " ++ tableClass), style "table-layout" "fixed" ]
            [ colgroup []
                [ col [ style "width" "28%" ] []
                , col [ style "width" "54%" ] []
                , col [ style "width" "18%" ] []
                ]
            , thead []
                [ tr []
                    [ th [ scope "col" ] [ text "Name" ]
                    , th [ scope "col" ] [ text "Description" ]
                    , th [ scope "col" ] [ text "Default" ]
                    ]
                ]
            , tbody []
                (rows
                    |> List.indexedMap
                        (\index row ->
                            let
                                -- Without the bottom border of the last row, which would be
                                -- a second line above the separator of the next section.
                                cellClass =
                                    if index == List.length rows - 1 then
                                        " border-bottom-0"

                                    else
                                        ""
                            in
                            tr []
                                [ td [ class ("text-break" ++ cellClass) ] [ code [] [ text row.name ] ]
                                , td [ class cellClass ] [ text row.description ]

                                -- Default values can be long (eg. secrets of 64 hex characters).
                                , td [ class ("text-break" ++ cellClass) ] [ code [] [ text row.default ] ]
                                ]
                        )
                )
            ]
        ]
