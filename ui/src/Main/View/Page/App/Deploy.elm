module Main.View.Page.App.Deploy exposing (..)

import Dict
import Html exposing (Html, a, button, code, details, div, h4, h5, h6, hr, li, p, span, summary, text, ul)
import Html.Attributes exposing (attribute, class, classList, href, id, style, tabindex, target, title)
import Html.Events exposing (stopPropagationOn)
import Json.Decode as Decode
import Main.Config exposing (..)
import Main.Config.App exposing (..)
import Main.Helpers.Html exposing (..)
import Main.Helpers.Markdown as Markdown
import Main.Helpers.Nix exposing (..)
import Main.Icons exposing (..)
import Main.Model exposing (..)
import Main.Model.Page exposing (..)
import Main.Model.Route exposing (..)
import Main.Update exposing (..)
import Main.Update.Types exposing (..)
import Main.View.Page.App.Run exposing (appImageReference, showForgeInputFlakesLatest, viewConfigForm)


nixosInstallerUrl : String
nixosInstallerUrl =
    "https://nixos.org/download/#nixos-iso"


hetznerCloudConsoleUrl : String
hetznerCloudConsoleUrl =
    "https://console.hetzner.cloud/"


hetznerServerImage : String
hetznerServerImage =
    "ubuntu-24.04"


hetznerServerType : String
hetznerServerType =
    "cpx22"


viewPageAppDeploy : Model -> PageApp -> Html Update
viewPageAppDeploy model pageApp =
    let
        routeApp =
            pageApp.pageApp_route

        onClickRoute =
            Route_App { routeApp | routeApp_deployShown = False }
    in
    if not pageApp.pageApp_route.routeApp_deployShown then
        text ""

    else
        div []
            [ div
                [ class "modal show"
                , style "display" "block"
                , attribute "data-testid" "deploy-modal-container"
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
                                , attribute "data-testid" "close-deploy-modal-button"
                                , onClick (Update_RouteWithoutHistory onClickRoute)
                                ]
                                []
                            ]
                        , div [ class "modal-body" ]
                            [ viewPageAppDeployTargets model pageApp
                            , div [ class "tab-content mb-5 p-3 border rounded" ]
                                [ viewPageAppDeployInstructions model pageApp pageApp.pageApp_route.routeApp_deployTarget ]
                            ]
                        ]
                    ]
                ]
            ]


viewPageAppDeployTargets : Model -> PageApp -> Html Update
viewPageAppDeployTargets model pageApp =
    ul [ class "nav nav-pills mb-4" ]
        (listDeployTarget
            |> List.map (viewPageAppDeployTarget model pageApp)
        )


viewPageAppDeployTarget : Model -> PageApp -> DeployTarget -> Html Update
viewPageAppDeployTarget _ pageApp deployTarget =
    li [ class "nav-item" ]
        [ a
            [ classList
                [ ( "nav-link", True )
                , ( "active", deployTarget == pageApp.pageApp_route.routeApp_deployTarget )
                ]
            , style "cursor" "pointer"
            , style "border" "none"
            , attribute "role" "tab"
            , id <| "deploy-" ++ showDeployTargetId deployTarget
            , let
                route =
                    pageApp.pageApp_route
              in
              onClick (Update_RouteWithoutHistory (Route_App { route | routeApp_deployTarget = deployTarget }))
            ]
            [ span [ class "fw-bold" ] [ text <| showDeployTarget deployTarget ]
            ]
        ]


viewPageAppDeployInstructions : Model -> PageApp -> DeployTarget -> Html Update
viewPageAppDeployInstructions model pageApp deployTarget =
    div []
        [ viewPageAppDeploySection "Configuration"
            [ viewPageAppDeployConfiguration model pageApp deployTarget
            , viewPageAppDeployCheck pageApp
            ]
        , viewPageAppDeploySection "Deployment"
            ([ viewPageAppDeployEnvironment
             , viewPageAppDeployPreparation pageApp deployTarget
             , viewPageAppDeployNixOSAnywhere pageApp
             ]
                ++ (if List.isEmpty (listAppSecrets pageApp.pageApp_app) then
                        []

                    else
                        [ viewPageAppDeploySecrets pageApp ]
                   )
            )
        , viewPageAppDeploySection "Update"
            [ viewPageAppDeployUpdate pageApp
            ]
        ]


viewPageAppDeploySection : String -> List (Html Update) -> Html Update
viewPageAppDeploySection sectionTitle steps =
    div [ class "mb-4" ]
        (h4 [ class "fw-bold border-bottom pb-2 mb-3" ] [ text sectionTitle ]
            :: List.intersperse (hr [] []) steps
        )


viewPageAppDeployConfiguration : Model -> PageApp -> DeployTarget -> Html Update
viewPageAppDeployConfiguration model pageApp deployTarget =
    div []
        (viewPageAppDeployStepHtml [ text "Create a NixOS system configuration in ", code [] [ text "flake.nix" ], text " file" ] "Configuration"
            :: viewPageAppDeployForms pageApp
            :: viewPageAppDeployFlake model pageApp deployTarget
            :: viewPageAppDeployOptions pageApp
        )


{-| The application secrets are generated on the target machine on its first start.
-}
viewPageAppDeploySecrets : PageApp -> Html Update
viewPageAppDeploySecrets pageApp =
    div []
        [ viewPageAppDeployStep "Read generated application secrets" "Application secrets"
        , bashCodeBlock <|
            "ssh root@<ip-address> grep -r . /var/lib/forge/secrets/"
                ++ pageApp.pageApp_app.app_name
        ]


{-| The service components that have a form: flags or configuration files.
The application parameters set the environment variables.
-}
deployFormComponents : PageApp -> List ( String, AppComponent )
deployFormComponents pageApp =
    appConfigurableComponents pageApp.pageApp_app
        |> List.filter
            (\( _, component ) ->
                not (List.isEmpty component.appComponent_configFiles)
                    || (component.appComponent_cli /= Nothing)
            )


{-| The key of the output of the form of a service component in `model_configForms`.
-}
deployFormKey : String -> String
deployFormKey name =
    "nixos:" ++ name


viewPageAppDeployForms : PageApp -> Html Update
viewPageAppDeployForms pageApp =
    case deployFormComponents pageApp of
        [] ->
            text ""

        components ->
            details [ class "mb-3", attribute "data-testid" "deploy-configure" ]
                (summary [] [ text "Configure services" ]
                    :: p [ class "mt-3 mb-1" ]
                        [ text "Change the values in the forms. The flake.nix file below sets the changed values." ]
                    :: List.concatMap
                        (\( name, component ) ->
                            [ h6 [] [ text name ]
                            , viewConfigForm
                                { key = deployFormKey name
                                , mode = "nixos"
                                , image = appImageReference pageApp.pageApp_app name
                                , name = name
                                , component = component
                                }
                            ]
                        )
                        components
                )


viewPageAppDeployEnvironment : Html Update
viewPageAppDeployEnvironment =
    div []
        [ viewPageAppDeployStep "Launch deployment environment (run all following commands inside it)" "Deployment environment"
        , bashCodeBlock "nix develop"
        ]


viewPageAppDeployPreparation : PageApp -> DeployTarget -> Html Update
viewPageAppDeployPreparation pageApp deployTarget =
    case deployTarget of
        DeployTarget_BareMetal ->
            div []
                [ viewPageAppDeployStep "Prepare a target machine" "Bare metal preparation"
                , p [ class "mb-1" ]
                    [ text "Boot from the "
                    , a [ href nixosInstallerUrl, target "_blank" ]
                        [ text "NixOS minimal installer" ]
                    , text ", log in and set root password and get machine IP address"
                    ]
                , bashCodeBlock <|
                    String.join "\n"
                        [ "passwd root"
                        , "ip address"
                        ]
                ]

        DeployTarget_Hetzner ->
            div []
                [ viewPageAppDeployStep "Prepare a target machine" "Hetzner Cloud preparation"
                , p [ class "mb-1" ]
                    [ text "Create a server in "
                    , a [ href hetznerCloudConsoleUrl, target "_blank" ]
                        [ text "Hetzner Cloud" ]
                    , text ", and get machine IP address"
                    ]
                , bashCodeBlock "export HCLOUD_TOKEN=<api-token>"
                , bashCodeBlock <|
                    String.join "\n"
                        [ "hcloud server create --name "
                            ++ pageApp.pageApp_app.app_name
                            ++ " --image "
                            ++ hetznerServerImage
                            ++ " --type "
                            ++ hetznerServerType
                            ++ " --ssh-key <key-name>"
                        ]
                ]


viewPageAppDeployCheck : PageApp -> Html Update
viewPageAppDeployCheck pageApp =
    div []
        [ viewPageAppDeployStep "Check the configuration" "Test configuration"
        , bashCodeBlock <|
            "nix eval .#nixosConfigurations."
                ++ pageApp.pageApp_app.app_name
                ++ ".config.system.build.toplevel"
        ]


{-| User facing NixOS options of the application module, set in the NixOS
system configuration of flake.nix.
-}
viewPageAppDeployOptions : PageApp -> List (Html Update)
viewPageAppDeployOptions pageApp =
    case pageApp.pageApp_app.app_services.appServices_runtimes.appServicesRuntimes_nixos.deployOptions of
        [] ->
            []

        options ->
            [ details [ class "mt-3" ]
                [ summary [] [ text "System configuration options" ]
                , ul [ class "mt-2 mb-0" ]
                    (options
                        |> List.map
                            (\option ->
                                li []
                                    [ code [] [ text option.appDeployOption_name ]
                                    , Markdown.render option.appDeployOption_description
                                    ]
                            )
                    )
                , p [ class "mb-0 small text-secondary" ]
                    [ text "Set these options in the NixOS system configuration "
                    , code [] [ text ("flake.nixosConfigurations." ++ pageApp.pageApp_app.app_name) ]
                    , text " section."
                    ]
                ]
            ]


viewPageAppDeployNixOSAnywhere : PageApp -> Html Update
viewPageAppDeployNixOSAnywhere pageApp =
    div []
        [ viewPageAppDeployStep "Deploy NixOS system" "NixOS deployment"
        , bashCodeBlock <|
            "nixos-anywhere --flake .#"
                ++ pageApp.pageApp_app.app_name
                ++ " --target-host root@<ip-address>"
        , viewPageAppDeployDone pageApp
        ]


viewPageAppDeployDone : PageApp -> Html Update
viewPageAppDeployDone pageApp =
    span []
        [ text "Deployment is done. Application is listening on "
        , a
            [ href
                ("app/"
                    ++ pageApp.pageApp_app.app_name
                    ++ "#"
                    ++ showRouteAppFocus RouteAppFocus_Configuration
                )
            ]
            [ text "available endpoints" ]
        , text "."
        ]


viewPageAppDeployUpdate : PageApp -> Html Update
viewPageAppDeployUpdate pageApp =
    div []
        [ viewPageAppDeployStep "Update deployed system after configuration changes" "Update"
        , bashCodeBlock <|
            "nixos-rebuild switch --flake .#"
                ++ pageApp.pageApp_app.app_name
                ++ " --target-host root@<ip-address>"
        ]


viewPageAppDeployFlake : Model -> PageApp -> DeployTarget -> Html Update
viewPageAppDeployFlake model pageApp deployTarget =
    let
        flakeHead =
            [ "# flake.nix"
            , "{"
            , "  inputs.forge.url = \"" ++ showForgeInputFlakesLatest model ++ "\";"
            , "  inputs.disko.url = \"github:nix-community/disko\";"
            , "  inputs.disko.inputs.nixpkgs.follows = \"forge/nixpkgs\";"
            , ""
            , "  outputs ="
            , "    inputs@{ self, ... }:"
            , "    inputs.forge.inputs.flake-parts.lib.mkFlake { inherit inputs; } {"
            , "      systems = [ \"x86_64-linux\" ];"
            , "      imports = [ inputs.forge.flakeModules.default ];"
            , ""
            , "      # NixOS system configuration"
            , "      flake.nixosConfigurations." ++ pageApp.pageApp_app.app_name ++ " = inputs.forge.inputs.nixpkgs.lib.nixosSystem {"
            , "        system = \"x86_64-linux\";"
            , "        modules = ["
            ]

        flakeTargetModules =
            case deployTarget of
                DeployTarget_BareMetal ->
                    []

                DeployTarget_Hetzner ->
                    [ "          # Hetzner Cloud virtual machine support"
                    , "          (inputs.forge.inputs.nixpkgs + \"/nixos/modules/profiles/qemu-guest.nix\")"
                    , ""
                    ]

        devShellTargetPackages =
            case deployTarget of
                DeployTarget_BareMetal ->
                    []

                DeployTarget_Hetzner ->
                    [ "              pkgs.hcloud" ]

        flakeTail =
            [ "          # Disk configuration"
            , "          inputs.disko.nixosModules.disko"
            , "          (inputs.forge.lib.deploy.defaultDiskoConfig { device = \"/dev/sda\"; })"
            , ""
            , "          # Boot configuration (supports legacy BIOS and UEFI machines)"
            , "          inputs.forge.lib.deploy.defaultBootLoaderConfig"
            , ""
            , "          # Check that SSH key is set"
            , "          inputs.forge.lib.deploy.sshKeyCheck"
            , ""
            , "          # System configuration"
            , "          {"
            , "            # Remote access (SSH) configuration"
            , "            services.openssh.enable = true;"
            , ""
            , "            # TODO: Set your public SSH key"
            , "            users.users.root.openssh.authorizedKeys.keys = ["
            , "              # \"ssh-ed25519 AAAA... user@host\""
            , "            ];"
            ]

        -- The recipe sets the parameters too, hence `lib.mkForce`.
        parametersConfig =
            if Dict.isEmpty pageApp.pageApp_app.app_parameters then
                []

            else
                ""
                    :: "            # Application parameters"
                    :: (pageApp.pageApp_app.app_parameters
                            |> Dict.toList
                            |> List.concatMap
                                (\( name, parameter ) ->
                                    [ "            # " ++ parameter.appParameter_description
                                    , "            parameters." ++ name ++ ".value = lib.mkForce " ++ parameter.appParameter_nixValue ++ ";"
                                    ]
                                )
                       )
                    ++ [ "" ]

        reverseProxyConfig =
            if pageApp.pageApp_app.app_services.appServices_reverseProxy.appReverseProxy_enable then
                [ ""
                , "            # Reverse proxy (HTTPS with Let's Encrypt certificate)"
                , "            # TODO: Set domain name of the application, pointing to IP address of the machine, and accept Let's Encrypt terms"
                , "            # forge.apps." ++ pageApp.pageApp_app.app_name ++ ".reverseProxy.domain = \"" ++ pageApp.pageApp_app.app_name ++ ".example.org\";"
                , "            # security.acme.acceptTerms = true;"
                , "            # security.acme.defaults.email = \"admin@example.org\";"
                ]

            else
                []

        flakeAppModule =
            [ ""
            , "            # NixOS release of the first installation, keep it unchanged after updates"
            , "            system.stateVersion = \"" ++ model.model_config.config_nixosStateVersion ++ "\";"
            , "          }"
            , ""
            , "          # Application module"
            , "          self.packages.x86_64-linux.apps." ++ pageApp.pageApp_app.app_name ++ ".nixosModules.default"
            , "        ];"
            , "      };"
            , ""
            , "      perSystem ="
            , "        { config, pkgs, lib, ... }:"
            , "        {"
            , "          # Application configuration"
            , "          forge.apps." ++ pageApp.pageApp_app.app_name ++ " = {"
            , "            enable = true;"
            ]

        flakeAppConfig =
            "            # Custom application recipe configuration"
                :: flakeParameters
                ++ [ "          };"
                   , ""
                   , "          # Shell environment"
                   , "          devShells.default = pkgs.mkShell {"
                   , "            packages = ["
                   , "              pkgs.nixos-anywhere"
                   , "              pkgs.nixos-rebuild"
                   ]

        flakeParameters =
            case
                deployFormComponents pageApp
                    |> List.concatMap
                        (\( name, _ ) ->
                            Dict.get (deployFormKey name) model.model_configForms
                                |> Maybe.map .nixos
                                |> Maybe.withDefault ""
                                |> String.lines
                                |> List.filter (not << String.isEmpty)
                        )
            of
                [] ->
                    [ "            # services.components.<name>.process.argv = lib.mkForce [ \"--flag\" ];" ]

                lines ->
                    List.map ((++) "            ") lines

        flakeEnd =
            [ "            ];"
            , "          };"
            , "        };"
            , "    };"
            , "}"
            ]
    in
    div
        [ style "height" "200px"
        , style "min-height" "100px"
        , style "overflow-y" "auto"
        , style "resize" "vertical"
        ]
        [ nixCodeBlock <|
            String.join "\n" (flakeHead ++ flakeTargetModules ++ flakeTail ++ reverseProxyConfig ++ flakeAppModule ++ parametersConfig ++ flakeAppConfig ++ devShellTargetPackages ++ flakeEnd)
        ]


{-| The docs link points to the `docsSection` heading of the deployment manual.
-}
viewPageAppDeployStep : String -> String -> Html Update
viewPageAppDeployStep stepText =
    viewPageAppDeployStepHtml [ text stepText ]


{-| Like `viewPageAppDeployStep`, with HTML in the step text.
-}
viewPageAppDeployStepHtml : List (Html Update) -> String -> Html Update
viewPageAppDeployStepHtml stepHtml docsSection =
    let
        docsAnchor =
            docsSection |> String.toLower |> String.replace " " "-"
    in
    div [ class "d-flex justify-content-between align-items-center mb-3" ]
        [ p [ style "margin-bottom" "0em" ] stepHtml
        , a
            [ href ("docs/manuals/user/deployment.html#" ++ docsAnchor)
            , class "d-flex align-items-center gap-1 text-decoration-none"
            , target "_blank"
            , title ("Deployment documentation: " ++ docsSection)
            ]
            [ iconBookHalf
            , text "Docs"
            ]
        ]
