module Main.View.Page.App.Run exposing (..)

import Dict
import Html exposing (Html, a, br, button, code, details, div, h5, h6, hr, li, node, p, small, span, summary, table, tbody, td, text, th, thead, tr, ul)
import Html.Attributes exposing (attribute, class, href, id, style, tabindex, target, title)
import Html.Events exposing (on, stopPropagationOn)
import Json.Decode as Decode
import Json.Encode as Encode
import Main.Config exposing (..)
import Main.Config.App exposing (..)
import Main.Helpers.Html exposing (..)
import Main.Helpers.Nix exposing (..)
import Main.Helpers.String exposing (shellQuote)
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


appRunContainerCommand : Model -> PageApp -> String
appRunContainerCommand model pageApp =
    String.concat
        [ "nix run "
        , showForgeInputFlakes model
        , "#"
        , pageApp.pageApp_app.app_outputName
        , ".container"
        ]


viewPageAppRunContainer : Model -> PageApp -> Html Update
viewPageAppRunContainer model pageApp =
    div []
        [ p [ style "margin-bottom" "0em" ] [ text "Run application services in OCI containers" ]
        , br [] []
        , bashCodeBlock (appRunContainerCommand model pageApp)
        , viewPageAppRunParameters model pageApp "run" "container"
        , viewPageAppRunSecrets pageApp
        , viewPageAppRunContainerConfigure model pageApp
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


viewPageAppRunContainerConfigure : Model -> PageApp -> Html Update
viewPageAppRunContainerConfigure model pageApp =
    case appConfigurableComponents pageApp.pageApp_app of
        [] ->
            text ""

        components ->
            div [ attribute "data-testid" "run-container-configure" ]
                [ hr [] []
                , details []
                    (summary [] [ text "Configure services" ]
                        :: p [ class "mt-3 mb-1" ]
                            [ text "Load the images into podman, without starting them. The commands below use these images." ]
                        :: bashCodeBlock (appRunContainerCommand model pageApp ++ ".load")
                        :: List.concatMap (viewPageAppRunContainerConfigureComponent model pageApp) components
                    )
                ]


viewPageAppRunContainerConfigureComponent : Model -> PageApp -> ( String, AppComponent ) -> List (Html Update)
viewPageAppRunContainerConfigureComponent model pageApp ( name, component ) =
    let
        variables =
            Dict.toList component.appComponent_environment

        configFiles =
            component.appComponent_configFiles

        run =
            appRunContainerCommand model pageApp

        image =
            appImageReference pageApp.pageApp_app name

        assignment ( key, variable ) =
            key ++ "=" ++ shellQuote (Maybe.withDefault "value" variable.environmentVariable_value)

        volumeOptions =
            List.map
                (\file ->
                    "-v " ++ shellQuote ("./" ++ file.appConfigFile_path ++ ":/config/" ++ file.appConfigFile_path ++ ":ro,z")
                )
                configFiles

        hasPublicConfig =
            Decode.decodeValue (Decode.keyValuePairs Decode.value) component.appComponent_publicConfig
                |> Result.map (not << List.isEmpty)
                |> Result.withDefault False

        hasOptions =
            component.appComponent_cli /= Nothing
    in
    [ h6 [] [ text name ]
    , p [ class "mb-1" ]
        [ text "Show the configuration of the image:" ]
    , bashCodeBlock (String.join " " [ "podman image inspect --format '{{ index .Labels \"usage\" }}'", image ])
    , if List.isEmpty variables then
        text ""

      else
        div []
            [ p [ class "mb-1" ]
                [ text "Set these environment variables with "
                , code [] [ text "-e" ]
                , text "."
                ]
            , table [ class "table table-sm" ]
                [ thead []
                    [ tr []
                        [ th [] [ text "Variable" ]
                        , th [] [ text "Default" ]
                        , th [] [ text "Description" ]
                        ]
                    ]
                , tbody [] (List.map viewPageAppRunContainerVariable variables)
                ]
            ]
    , if List.isEmpty variables && not hasPublicConfig && not hasOptions then
        text ""

      else
        div []
            [ p [ class "mb-1" ]
                (text "Change the values in the form to make a command."
                    :: (if hasOptions then
                            [ text " If a command line option changes, the command gives all arguments after the image name. They replace the default arguments of the image." ]

                        else
                            []
                       )
                    ++ (if hasPublicConfig then
                            [ text " If a field of a configuration file changes, the command mounts the file." ]

                        else
                            []
                       )
                )
            , viewConfigForm { key = image, mode = "podman", image = image, name = name, component = component }
            , bashCodeBlock (Dict.get image model.model_configForms |> Maybe.map .command |> Maybe.withDefault ("podman run " ++ image))
            , case Dict.get image model.model_configForms |> Maybe.map .nixos |> Maybe.withDefault "" of
                "" ->
                    text ""

                nixos ->
                    div []
                        [ p [ class "mb-1" ]
                            [ text "The same values in "
                            , code [] [ text ("forge.apps." ++ pageApp.pageApp_app.app_name) ]
                            , text " of a flake with Forge:"
                            ]
                        , nixCodeBlock nixos
                        ]
            ]
    , if List.isEmpty configFiles then
        text ""

      else
        div []
            [ p [ class "mb-1" ] [ text "Replace a configuration file with a mount at /config:" ]
            , ul [] (List.map viewPageAppRunContainerConfigFile configFiles)
            , bashCodeBlock (String.join " " ([ "podman run" ] ++ volumeOptions ++ [ image ]))
            ]
    , case appComponentReferences component of
        [] ->
            text ""

        references ->
            div []
                [ p [ class "mb-1" ] [ text "Upstream references:" ]
                , ul []
                    (List.map
                        (\( title_, link ) -> li [] [ a [ href link, target "_blank" ] [ text title_ ] ])
                        references
                    )
                ]
    , if List.isEmpty variables && List.isEmpty configFiles then
        text ""

      else
        details []
            [ summary [] [ text "Configure with Nix" ]
            , br [] []
            , if List.isEmpty variables then
                text ""

              else
                bashCodeBlock (String.join " " (List.map assignment variables ++ [ run ]))
            , if List.isEmpty configFiles then
                text ""

              else
                div []
                    [ p [ class "mb-1" ]
                        [ text "Replace configuration files with files in "
                        , code [] [ text ("$FORGE_CONFIG_DIR/" ++ name) ]
                        , text ":"
                        ]
                    , bashCodeBlock ("FORGE_CONFIG_DIR=./config " ++ run)
                    ]
            ]
    ]


{-| Reference of the image of a service component: `<app>-<service>`, or
`<app>` if the service has the name of the app. `imageName` in
`forge/modules/apps/services/runtimes/container/default.nix` uses the same rule.
-}
appImageReference : App -> String -> String
appImageReference app name =
    "localhost/"
        ++ (if name == app.app_name then
                app.app_name

            else
                app.app_name ++ "-" ++ name
           )
        ++ ":latest"


viewPageAppRunContainerConfigFile : AppConfigFile -> Html Update
viewPageAppRunContainerConfigFile file =
    li []
        [ code [] [ text file.appConfigFile_path ]
        , case file.appConfigFile_format of
            Just format ->
                text (" (" ++ format ++ ")")

            Nothing ->
                text ""
        ]


viewPageAppRunContainerVariable : ( String, EnvironmentVariable ) -> Html Update
viewPageAppRunContainerVariable ( key, variable ) =
    tr []
        [ td [] [ code [] [ text key ] ]
        , td [] [ code [] [ text (Maybe.withDefault "" variable.environmentVariable_value) ] ]
        , td []
            [ text
                (String.join " "
                    (variable.environmentVariable_description
                        :: (variable.environmentVariable_enum
                                |> Maybe.map (\values -> [ "One of: " ++ String.join ", " values ++ "." ])
                                |> Maybe.withDefault []
                           )
                    )
                )
            ]
        ]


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


{-| The `forge-config-form` element of a service component. The key of the
element is the key of its output in `model_configForms`.
-}
viewConfigForm : { key : String, mode : String, image : String, name : String, component : AppComponent } -> Html Update
viewConfigForm { key, mode, image, name, component } =
    node "forge-config-form"
        [ attribute "image" image
        , attribute "component" name
        , attribute "mode" mode
        , attribute "environment" (Encode.encode 0 component.appComponent_publicEnvironmentSchema)
        , attribute "config" (Encode.encode 0 component.appComponent_publicConfig)
        , attribute "cli" (component.appComponent_cli |> Maybe.map (Encode.encode 0) |> Maybe.withDefault "null")
        , on "forge-command"
            (Decode.field "detail"
                (Decode.map2 ConfigFormOutput
                    (Decode.field "command" Decode.string)
                    (Decode.field "nixos" Decode.string)
                )
                |> Decode.map (Update_ConfigForm key)
            )
        ]
        []
