module Main.View.Page.App.Deploy exposing (..)

import Dict
import Html exposing (Html, a, button, code, details, div, h5, hr, li, p, span, summary, text, ul)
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
import Main.View.Page.App.Run exposing (showForgeInputFlakesLatest)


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


{-| A step of deployment instructions: its title, the heading of deployment
manual which documents it, and its content (eg. commands).
-}
type alias DeployStep =
    { title : List (Html Update)
    , docsSection : String
    , content : List (Html Update)
    }


{-| A collapsible section of deployment steps, open at first if `open`.
-}
type alias DeploySection =
    { title : String
    , open : Bool
    , steps : List DeployStep
    }


viewPageAppDeployInstructions : Model -> PageApp -> DeployTarget -> Html Update
viewPageAppDeployInstructions model pageApp deployTarget =
    viewPageAppDeploySections
        [ { title = "Configuration"
          , open = True
          , steps =
                [ deployStepConfiguration model pageApp deployTarget
                , deployStepCheck pageApp
                ]
          }
        , { title = "Deployment"
          , open = False
          , steps =
                [ deployStepEnvironment
                , deployStepPreparation pageApp deployTarget
                , deployStepNixOSAnywhere pageApp
                ]
                    ++ (if List.isEmpty (listAppSecrets pageApp.pageApp_app) then
                            []

                        else
                            [ deployStepSecrets pageApp ]
                       )
          }
        , { title = "Maintenance"
          , open = False
          , steps = [ deployStepUpdate pageApp ]
          }
        ]


{-| Sections with their steps numbered from 1, across sections.
-}
viewPageAppDeploySections : List DeploySection -> Html Update
viewPageAppDeploySections sections =
    sections
        |> List.foldl
            (\section ( firstNumber, views ) ->
                ( firstNumber + List.length section.steps
                , views ++ [ viewPageAppDeploySection firstNumber section ]
                )
            )
            ( 1, [] )
        |> Tuple.second
        |> div [ class "accordion deploy-sections" ]


viewPageAppDeploySection : Int -> DeploySection -> Html Update
viewPageAppDeploySection firstNumber section =
    details
        (class "accordion-item"
            :: (if section.open then
                    [ attribute "open" "" ]

                else
                    []
               )
        )
        [ summary [ class "accordion-button accordion-header fw-bold" ] [ text section.title ]
        , div [ class "accordion-body" ]
            (section.steps
                |> List.indexedMap (\index step -> viewPageAppDeployStep (firstNumber + index) step)
                |> List.intersperse (hr [] [])
            )
        ]


deployStepConfiguration : Model -> PageApp -> DeployTarget -> DeployStep
deployStepConfiguration model pageApp deployTarget =
    { title = [ text "Create a NixOS system configuration in ", code [] [ text "flake.nix" ], text " file" ]
    , docsSection = "Configuration"
    , content =
        viewPageAppDeployFlake model pageApp deployTarget
            :: viewPageAppDeployOptions pageApp
    }


{-| The application secrets are generated on the target machine on its first start.
-}
deployStepSecrets : PageApp -> DeployStep
deployStepSecrets pageApp =
    deployStep "Read generated application secrets"
        "Application secrets"
        [ bashCodeBlock <|
            "ssh root@<ip-address> grep -r . /var/lib/forge/secrets/"
                ++ pageApp.pageApp_app.app_name
        ]


deployStepEnvironment : DeployStep
deployStepEnvironment =
    deployStep "Launch deployment environment for the following commands"
        "Deployment environment"
        [ bashCodeBlock "nix develop" ]


deployStepPreparation : PageApp -> DeployTarget -> DeployStep
deployStepPreparation pageApp deployTarget =
    case deployTarget of
        DeployTarget_BareMetal ->
            deployStep "Prepare a target machine"
                "Bare metal preparation"
                [ p [ class "mb-1" ]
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
            deployStep "Prepare a target machine"
                "Hetzner Cloud preparation"
                [ p [ class "mb-1" ]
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


deployStepCheck : PageApp -> DeployStep
deployStepCheck pageApp =
    deployStep "Check the configuration"
        "Test configuration"
        [ bashCodeBlock <|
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
            let
                -- Options are shown without the prefix of the app module
                -- (eg. `secrets.web.token` of `forge.apps.<name>.secrets.web.token`).
                appOptionsPrefix =
                    "forge.apps." ++ pageApp.pageApp_app.app_name

                showOptionName name =
                    if String.startsWith (appOptionsPrefix ++ ".") name then
                        String.dropLeft (String.length appOptionsPrefix + 1) name

                    else
                        name
            in
            [ details [ class "collapsible mt-3" ]
                [ summary [] [ text "System configuration options" ]
                , div [ class "mt-2" ]
                    [ viewTable "mb-2"
                        [ { header = "Name", width = "35%", breakText = True }
                        , { header = "Description", width = "65%", breakText = False }
                        ]
                        (options
                            |> List.map
                                (\option ->
                                    [ code [] [ text (showOptionName option.appDeployOption_name) ]
                                    , Markdown.render option.appDeployOption_description
                                    ]
                                )
                        )
                    ]
                , p [ class "mb-0 small text-secondary" ]
                    [ text "Set these options in "
                    , code [] [ text ("flake.nixosConfigurations." ++ pageApp.pageApp_app.app_name) ]
                    , text " as "
                    , code [] [ text (appOptionsPrefix ++ ".<name>") ]
                    , text "."
                    ]
                ]
            ]


deployStepNixOSAnywhere : PageApp -> DeployStep
deployStepNixOSAnywhere pageApp =
    deployStep "Deploy NixOS system"
        "NixOS deployment"
        [ bashCodeBlock <|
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


deployStepUpdate : PageApp -> DeployStep
deployStepUpdate pageApp =
    deployStep "Update deployed system after configuration changes"
        "Update"
        [ bashCodeBlock <|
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
            ]

        -- Unfree packages of the NixOS system, eg. of NixOS services enabled
        -- by the application.
        unfreeSystemConfig =
            if pageApp.pageApp_app.app_unfree then
                [ ""
                , "            # Allow unfree packages of the system, required by this application"
                , "            nixpkgs.config.allowUnfree = true;"
                ]

            else
                []

        unfreeConfig =
            if pageApp.pageApp_app.app_unfree then
                [ "          # Allow unfree packages, required by this application"
                , "          forge.allowUnfree = true;"
                , ""
                ]

            else
                []

        flakeAppConfigHead =
            [ "          # Application configuration"
            , "          forge.apps." ++ pageApp.pageApp_app.app_name ++ " = {"
            , "            enable = true;"
            ]

        flakeAppConfig =
            [ "            # Custom application recipe configuration"
            , "            # services.components.<name>.process.environment.VARIABLE = \"value\";"
            , "          };"
            , ""
            , "          # Shell environment"
            , "          devShells.default = pkgs.mkShell {"
            , "            packages = ["
            , "              pkgs.nixos-anywhere"
            , "              pkgs.nixos-rebuild"
            ]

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
            String.join "\n" (flakeHead ++ flakeTargetModules ++ flakeTail ++ reverseProxyConfig ++ unfreeSystemConfig ++ flakeAppModule ++ unfreeConfig ++ flakeAppConfigHead ++ parametersConfig ++ flakeAppConfig ++ devShellTargetPackages ++ flakeEnd)
        ]


{-| Step with a plain text title.
-}
deployStep : String -> String -> List (Html Update) -> DeployStep
deployStep stepTitle docsSection content =
    { title = [ text stepTitle ]
    , docsSection = docsSection
    , content = content
    }


{-| Step `number` with its title and a link to `docsSection` heading of
the deployment manual, followed by its content.
-}
viewPageAppDeployStep : Int -> DeployStep -> Html Update
viewPageAppDeployStep number step =
    let
        docsAnchor =
            step.docsSection |> String.toLower |> String.replace " " "-"
    in
    div []
        (div [ class "d-flex justify-content-between align-items-center mb-3" ]
            [ p [ style "margin-bottom" "0em" ]
                (span [ class "fw-bold me-1" ] [ text (String.fromInt number ++ ".") ]
                    :: step.title
                )
            , a
                [ href ("docs/manuals/user/deployment.html#" ++ docsAnchor)
                , class "d-flex align-items-center gap-1 text-decoration-none"
                , target "_blank"
                , title ("Deployment documentation: " ++ step.docsSection)
                ]
                [ iconBookHalf
                , text "Docs"
                ]
            ]
            :: step.content
        )
