module Main.View.Page.App.Run exposing (..)

import Dict
import Html exposing (Html, a, br, button, code, details, div, h5, hr, label, li, option, p, select, small, span, summary, text, ul)
import Html.Attributes exposing (attribute, class, for, href, id, selected, style, tabindex, target, title, value)
import Html.Events exposing (onInput, stopPropagationOn)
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
        , bashCodeBlock <|
            String.concat
                [ "nix run "
                , showForgeInputFlakes model
                , "#"
                , pageApp.pageApp_app.app_outputName
                , ".program"
                ]
        , viewPageAppRunParameters model pageApp "run" "program"
        ]


viewPageAppRunShell : Model -> PageApp -> Html Update
viewPageAppRunShell model pageApp =
    div []
        [ p [ style "margin-bottom" "0em" ]
            [ text "Enter a shell environment with CLI or GUI programs available" ]
        , br [] []
        , bashCodeBlock <|
            String.concat
                [ "nix shell "
                , showForgeInputFlakes model
                , "#"
                , pageApp.pageApp_app.app_outputName
                ]
        , viewPageAppRunParameters model pageApp "shell" ""
        ]


viewPageAppRunContainer : Model -> PageApp -> Html Update
viewPageAppRunContainer model pageApp =
    div []
        [ p [ style "margin-bottom" "0em" ] [ text "Run application services in OCI containers" ]
        , br [] []
        , bashCodeBlock <|
            String.concat
                [ "nix run "
                , showForgeInputFlakes model
                , "#"
                , pageApp.pageApp_app.app_outputName
                , ".container"
                ]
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
                , p [ class "mt-3 mb-1" ] [ text "Parameters:" ]
                , ul []
                    (app.app_parameters
                        |> Dict.toList
                        |> List.map
                            (\( name, parameter ) ->
                                li []
                                    [ code [] [ text name ]
                                    , text (" – " ++ parameter.appParameter_description ++ " (default: ")
                                    , code [] [ text parameter.appParameter_value ]
                                    , text ")"
                                    ]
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
                    , ul []
                        (secrets
                            |> List.map
                                (\( componentName, secretName, secret ) ->
                                    li []
                                        [ code [] [ text (componentName ++ "." ++ secretName) ]
                                        , text (" – " ++ secret.appSecret_description ++ " (default: ")
                                        , code [] [ text secret.appSecret_value ]
                                        , text ")"
                                        ]
                                )
                        )
                    , p [ class "text-body-secondary small mb-0" ]
                        [ text "Default secrets are insecure and used only for evaluation. "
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
        , bashCodeBlock <|
            String.concat
                [ "nix run "
                , showForgeInputFlakes model
                , "#"
                , pageApp.pageApp_app.app_outputName
                , ".vm"
                ]
        , viewPageAppRunParameters model pageApp "run" "vm"
        , viewPageAppRunSecrets pageApp
        , hr [] []
        , viewPageAppRunNixOSBuildImage model pageApp
        ]


viewPageAppRunNixOSBuildImage : Model -> PageApp -> Html Update
viewPageAppRunNixOSBuildImage model pageApp =
    let
        imageOutput =
            String.concat
                [ pageApp.pageApp_app.app_outputName
                , ".images."
                , selectedImageVariant model pageApp
                ]
    in
    details [ attribute "data-testid" "run-nixos-build-image" ]
        [ summary [] [ text "Build disk images for deployment" ]
        , br [] []
        , viewImageVariantSelect model pageApp "run-nixos-image-variant"
        , bashCodeBlock <|
            String.concat
                [ "nix build "
                , showForgeInputFlakes model
                , "#"
                , imageOutput
                ]
        , p [ class "mt-2 mb-0" ]
            [ small []
                [ text "The image is in the "
                , code [] [ text "./result" ]
                , text " directory. Unlike the VM, images have no root password. Cloud image variants get SSH keys from the provider. "
                , a [ href "https://nixos.org/manual/nixos/stable/#sec-image-nixos-rebuild-build-image", target "_blank" ]
                    [ text "Learn more about image variants." ]
                ]
            ]
        ]


selectedImageVariant : Model -> PageApp -> String
selectedImageVariant model pageApp =
    let
        preferences =
            model.model_preferences

        imageVariants =
            pageApp.pageApp_app.app_services.appServices_runtimes.appServicesRuntimes_nixos.imageVariants
    in
    -- Use the last selected variant if this application supports it.
    if List.member preferences.preferences_imageVariant imageVariants then
        preferences.preferences_imageVariant

    else
        List.head imageVariants |> Maybe.withDefault preferences.preferences_imageVariant


viewImageVariantSelect : Model -> PageApp -> String -> Html Update
viewImageVariantSelect model pageApp selectId =
    let
        preferences =
            model.model_preferences

        imageVariant =
            selectedImageVariant model pageApp
    in
    div [ class "d-flex align-items-center gap-2 mb-2" ]
        [ label [ for selectId, class "text-nowrap" ] [ text "Image variant" ]
        , select
            [ id selectId
            , class "form-select form-select-sm w-auto"
            , attribute "data-testid" selectId
            , onInput (\variant -> Update_SetPreferences { preferences | preferences_imageVariant = variant })
            ]
            (pageApp.pageApp_app.app_services.appServices_runtimes.appServicesRuntimes_nixos.imageVariants
                |> List.map
                    (\variant ->
                        option [ value variant, selected (variant == imageVariant) ] [ text variant ]
                    )
            )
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
