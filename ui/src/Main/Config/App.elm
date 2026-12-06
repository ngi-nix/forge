module Main.Config.App exposing (..)

import Dict exposing (Dict)
import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode
import Main.Helpers.Json.Decode as Decode


type alias App =
    { app_name : AppName
    , app_outputName : AppName
    , app_displayName : String
    , app_description : String
    , app_longDescription : String
    , app_usage : String
    , app_programs : AppPrograms
    , app_services : AppServices
    , app_ngi : Ngi
    , app_links : AppLinks
    , app_recipePath : String
    , app_maintainers : List Maintainer
    , app_hasIcon : Bool
    , app_categories : List String
    , app_broken : Bool
    , app_unfree : Bool
    , app_screenshots : List AppScreenshot
    , app_parameters : Dict String AppParameter
    }


{-| Whether the app is in the category, or `True` if there is no category.
-}
appInCategory : Maybe String -> App -> Bool
appInCategory category app =
    category |> Maybe.map (\c -> List.member c app.app_categories) |> Maybe.withDefault True


decodeApp : Decoder App
decodeApp =
    App
        |> Decode.flipMap (Decode.field "name" Decode.string)
        |> Decode.andMap (Decode.field "outputName" Decode.string)
        |> Decode.andMap (Decode.field "displayName" Decode.string)
        |> Decode.andMap (Decode.field "description" Decode.string)
        |> Decode.andMap (Decode.field "longDescription" Decode.string)
        |> Decode.andMap (Decode.field "usage" Decode.string)
        |> Decode.andMap (Decode.field "programs" decodeAppPrograms)
        |> Decode.andMap (Decode.field "services" decodeAppServices)
        |> Decode.andMap (Decode.field "ngi" decodeNgi)
        |> Decode.andMap (Decode.field "links" decodeAppLinks)
        |> Decode.andMap (Decode.field "recipePath" Decode.string)
        |> Decode.andMap (Decode.field "maintainers" (Decode.list decodeMaintainer))
        |> Decode.andMap (Decode.field "icon" (Decode.nullable Decode.string |> Decode.map (\icon -> icon /= Nothing)))
        |> Decode.andMap (Decode.field "categories" (Decode.list Decode.string))
        |> Decode.andMap (Decode.field "broken" Decode.bool)
        |> Decode.andMap (Decode.field "unfree" Decode.bool)
        |> Decode.andMap (Decode.field "screenshots" (Decode.list decodeAppScreenshot))
        |> Decode.andMap decodeAppParameters


type alias AppScreenshot =
    { appScreenshot_caption : String
    }


decodeAppScreenshot : Decoder AppScreenshot
decodeAppScreenshot =
    Decode.map AppScreenshot
        (Decode.field "caption" Decode.string)


type alias AppParameter =
    { -- Value as it is written on the command line (eg. `hello`).
      appParameter_value : String

    -- Value as it is written in Nix (eg. `"hello"`).
    , appParameter_nixValue : String
    , appParameter_description : String
    }


{-| The values of the parameters are in `parameters`,
and their descriptions in `parameterDescriptions`.
-}
decodeAppParameters : Decoder (Dict String AppParameter)
decodeAppParameters =
    Decode.map2
        (\values descriptions ->
            values
                |> Dict.map
                    (\name ( value, nixValue ) ->
                        AppParameter value nixValue (Dict.get name descriptions |> Maybe.withDefault "")
                    )
        )
        (Decode.field "parameters" (Decode.dict decodeAppParameterValue))
        (Decode.field "parameterDescriptions" (Decode.dict Decode.string))


{-| Value of a parameter, as it is written on the command line and in Nix.
-}
decodeAppParameterValue : Decoder ( String, String )
decodeAppParameterValue =
    let
        same value =
            ( value, value )
    in
    Decode.oneOf
        [ Decode.string |> Decode.map (\value -> ( value, showNixString value ))
        , Decode.int |> Decode.map (String.fromInt >> same)
        , Decode.bool
            |> Decode.map
                (\value ->
                    if value then
                        same "true"

                    else
                        same "false"
                )
        , Decode.null ( "", "null" )
        ]


{-| Nix string literal of the `string`.
-}
showNixString : String -> String
showNixString string =
    "\""
        ++ (string
                |> String.replace "\\" "\\\\"
                |> String.replace "\"" "\\\""
                |> String.replace "${" "\\${"
           )
        ++ "\""


type alias AppName =
    String


type alias Drv =
    { drv_name : String
    , drv_pname : String
    , drv_version : String
    , drv_broken : Bool
    , drv_unfree : Bool
    }


decodeDrv : Decoder Drv
decodeDrv =
    Decode.map5 Drv
        (Decode.field "name" Decode.string)
        (Decode.field "pname" Decode.string)
        (Decode.field "version" Decode.string)
        (Decode.field "broken" Decode.bool)
        (Decode.field "unfree" Decode.bool)


type alias AppProgramsRuntimesProgram =
    { enable : Bool
    }


type alias AppProgramsRuntimesShell =
    { enable : Bool
    }


type alias AppProgramsRuntimes =
    { appProgramsRuntimes_program : AppProgramsRuntimesProgram
    , appProgramsRuntimes_shell : AppProgramsRuntimesShell
    }


type alias AppPrograms =
    { appPrograms_runtimes : AppProgramsRuntimes
    , appPrograms_mainProgram : String
    , appPrograms_packages : List Drv
    , appPrograms_mainPackage : Maybe Drv
    }


decodeAppPrograms : Decoder AppPrograms
decodeAppPrograms =
    Decode.map4 AppPrograms
        (Decode.field "runtimes" decodeAppProgramsRuntimes)
        (Decode.field "mainProgram" Decode.string)
        (Decode.field "packages" (Decode.list decodeDrv))
        (Decode.field "mainPackage" (Decode.nullable decodeDrv))


decodeAppProgramsRuntimes : Decoder AppProgramsRuntimes
decodeAppProgramsRuntimes =
    Decode.map2 AppProgramsRuntimes
        (Decode.field "program" decodeAppProgramsRuntimesProgram)
        (Decode.field "shell" decodeAppProgramsRuntimesShell)


decodeAppProgramsRuntimesProgram : Decoder AppProgramsRuntimesProgram
decodeAppProgramsRuntimesProgram =
    Decode.map AppProgramsRuntimesProgram
        (Decode.field "enable" Decode.bool)


decodeAppProgramsRuntimesShell : Decoder AppProgramsRuntimesShell
decodeAppProgramsRuntimesShell =
    Decode.map AppProgramsRuntimesShell
        (Decode.field "enable" Decode.bool)


type alias AppEndpoint =
    { appEndpoint_port : Int
    , appEndpoint_forwardedPort : Int
    , appEndpoint_appProtocol : String
    , appEndpoint_protocol : String

    -- Served by the reverse proxy, hence internal.
    , appEndpoint_proxied : Bool
    }


decodeAppEndpoint : Decoder AppEndpoint
decodeAppEndpoint =
    Decode.map5 AppEndpoint
        (Decode.field "port" Decode.int)
        (Decode.field "forwardedPort" Decode.int)
        (Decode.field "appProtocol" Decode.string)
        (Decode.field "protocol" Decode.string)
        (Decode.at [ "proxy", "path" ] (Decode.nullable Decode.string) |> Decode.map ((/=) Nothing))


{-| Decode named endpoints of a service component or resource.
-}
decodeAppEndpoints : Decoder (List AppEndpoint)
decodeAppEndpoints =
    Decode.field "endpoints" (Decode.dict decodeAppEndpoint |> Decode.map Dict.values)


{-| Whether the endpoint can be opened in a web browser.
-}
isAppEndpointWeb : AppEndpoint -> Bool
isAppEndpointWeb endpoint =
    List.member endpoint.appEndpoint_appProtocol [ "http", "https" ]


type alias AppResource =
    { appResource_enable : Bool
    , appResource_endpoints : List AppEndpoint
    }


decodeAppResource : Decoder AppResource
decodeAppResource =
    Decode.map2 AppResource
        (Decode.field "enable" Decode.bool)
        decodeAppEndpoints


type alias EnvironmentVariable =
    { environmentVariable_description : String
    , -- Default value of the variable.
      environmentVariable_value : Maybe String
    , environmentVariable_enum : Maybe (List String)
    }


{-| Decode an app parameter with `environment`.
-}
decodeEnvironmentVariable : Decoder EnvironmentVariable
decodeEnvironmentVariable =
    Decode.map3 EnvironmentVariable
        (Decode.field "description" Decode.string)
        (Decode.field "value"
            (Decode.nullable
                (Decode.oneOf
                    [ Decode.string
                    , Decode.map String.fromInt Decode.int
                    , Decode.map
                        (\value ->
                            if value then
                                "true"

                            else
                                "false"
                        )
                        Decode.bool
                    ]
                )
            )
        )
        (Decode.field "enum" (Decode.nullable (Decode.list Decode.string)))


type alias AppConfigFile =
    { appConfigFile_path : String
    , appConfigFile_format : Maybe String
    }


type alias AppReferences =
    { appReferences_commandLine : Maybe String
    , appReferences_environment : Maybe String
    , appReferences_configFile : Maybe String
    }


decodeAppReferences : Decoder AppReferences
decodeAppReferences =
    Decode.map3 AppReferences
        (Decode.field "commandLine" (Decode.nullable Decode.string))
        (Decode.field "environment" (Decode.nullable Decode.string))
        (Decode.field "configFile" (Decode.nullable Decode.string))


type alias AppComponent =
    { appComponent_endpoints : List AppEndpoint
    , appComponent_secrets : Dict String AppSecret
    , appComponent_environment : Dict String EnvironmentVariable
    , appComponent_configFiles : List AppConfigFile
    , appComponent_references : AppReferences
    , -- `process.publicEnvironmentSchema` and `process.publicConfig` for the `forge-config-form` element.
      appComponent_publicEnvironmentSchema : Decode.Value
    , appComponent_publicConfig : Decode.Value
    , -- `process.usageSpec` and `process.argvValue` as `{ spec, value }`, if the image gives its arguments to the service without change.
      appComponent_cli : Maybe Decode.Value
    }


decodeAppComponent : Decoder AppComponent
decodeAppComponent =
    AppComponent
        |> Decode.flipMap decodeAppEndpoints
        |> Decode.andMap (Decode.field "secrets" (Decode.dict decodeAppSecret))
        |> Decode.andMap (Decode.at [ "process", "publicEnvironment" ] (Decode.dict decodeEnvironmentVariable))
        |> Decode.andMap
            (Decode.at [ "process", "configData" ]
                (Decode.dict decodeAppConfigFile
                    |> Decode.map (Dict.values >> List.filterMap identity)
                )
            )
        |> Decode.andMap (Decode.at [ "process", "references" ] decodeAppReferences)
        |> Decode.andMap (Decode.at [ "process", "publicEnvironmentSchema" ] Decode.value)
        |> Decode.andMap (Decode.at [ "process", "publicConfig" ] Decode.value)
        |> Decode.andMap decodeAppComponentCli


type alias AppSecret =
    { -- Insecure default value.
      appSecret_value : String
    , appSecret_description : String
    }


decodeAppSecret : Decoder AppSecret
decodeAppSecret =
    Decode.map2 AppSecret
        (Decode.field "value" Decode.string)
        (Decode.field "description" Decode.string)


{-| Secrets of all service components, with their component names.
-}
listAppSecrets : App -> List ( String, String, AppSecret )
listAppSecrets app =
    app.app_services.appServices_components
        |> Dict.toList
        |> List.concatMap
            (\( componentName, component ) ->
                component.appComponent_secrets
                    |> Dict.toList
                    |> List.map (\( secretName, secret ) -> ( componentName, secretName, secret ))
            )


decodeAppComponentCli : Decoder (Maybe Decode.Value)
decodeAppComponentCli =
    Decode.map2
        (\spec value ->
            Maybe.map2
                (\specValue argvValue ->
                    Encode.object
                        [ ( "spec", specValue )
                        , ( "value", argvValue )
                        ]
                )
                spec
                value
        )
        (decodeNonNull [ "process", "usageSpec" ])
        (decodeNonNull [ "process", "argvValue" ])


{-| The value at a path, if it is there and not `null`.
-}
decodeNonNull : List String -> Decoder (Maybe Decode.Value)
decodeNonNull path =
    Decode.maybe (Decode.at path Decode.value)
        |> Decode.map
            (Maybe.andThen
                (\value ->
                    if value == Encode.null then
                        Nothing

                    else
                        Just value
                )
            )


{-| An enabled configuration file.
-}
decodeAppConfigFile : Decoder (Maybe AppConfigFile)
decodeAppConfigFile =
    Decode.map3
        (\enable path format ->
            if enable then
                Just (AppConfigFile path format)

            else
                Nothing
        )
        (Decode.field "enable" Decode.bool)
        (Decode.field "path" Decode.string)
        (Decode.field "format" (Decode.nullable Decode.string))


{-| Service components that have settings to change after the build.
-}
appConfigurableComponents : App -> List ( String, AppComponent )
appConfigurableComponents app =
    app.app_services.appServices_components
        |> Dict.toList
        |> List.filter
            (\( _, component ) ->
                not (Dict.isEmpty component.appComponent_environment)
                    || not (List.isEmpty component.appComponent_configFiles)
                    || (component.appComponent_cli /= Nothing)
                    || (appComponentReferences component /= [])
            )


{-| Upstream references of a service component, as pairs of title and URL.
-}
appComponentReferences : AppComponent -> List ( String, String )
appComponentReferences component =
    let
        references =
            component.appComponent_references
    in
    List.filterMap
        (\( title, link ) -> Maybe.map (Tuple.pair title) link)
        [ ( "Command line", references.appReferences_commandLine )
        , ( "Environment variables", references.appReferences_environment )
        , ( "Configuration files", references.appReferences_configFile )
        ]


type alias AppServices =
    { appServices_components : Dict String AppComponent
    , appServices_resources : Dict String AppResource
    , appServices_reverseProxy : AppReverseProxy
    , appServices_runtimes : AppServicesRuntimes
    }


decodeAppServices : Decoder AppServices
decodeAppServices =
    Decode.map4 AppServices
        (Decode.field "components" (Decode.dict decodeAppComponent))
        -- Keep only enabled resources
        (Decode.field "resources"
            (Decode.dict decodeAppResource
                |> Decode.map (Dict.filter (\_ resource -> resource.appResource_enable))
            )
        )
        (Decode.field "reverseProxy" decodeAppReverseProxy)
        (Decode.field "runtimes" decodeAppServicesRuntimes)


type alias AppReverseProxy =
    { appReverseProxy_enable : Bool
    , appReverseProxy_endpoint : AppEndpoint
    }


decodeAppReverseProxy : Decoder AppReverseProxy
decodeAppReverseProxy =
    Decode.map2 AppReverseProxy
        (Decode.field "enable" Decode.bool)
        (Decode.field "endpoint" decodeAppEndpoint)


decodeAppServicesRuntimes : Decoder AppServicesRuntimes
decodeAppServicesRuntimes =
    Decode.map2 AppServicesRuntimes
        (Decode.field "container" decodeAppServicesRuntimesContainer)
        (Decode.field "nixos" decodeAppServicesRuntimesNixos)


type alias AppServicesRuntimes =
    { appServicesRuntimes_container : AppServicesRuntimesContainer
    , appServicesRuntimes_nixos : AppServicesRuntimesNixos
    }


type alias AppServicesRuntimesContainer =
    { enable : Bool
    }


decodeAppServicesRuntimesContainer : Decoder AppServicesRuntimesContainer
decodeAppServicesRuntimesContainer =
    Decode.map AppServicesRuntimesContainer
        (Decode.field "enable" Decode.bool)


type alias AppServicesRuntimesNixos =
    { enable : Bool
    , deployOptions : List AppDeployOption
    }


decodeAppServicesRuntimesNixos : Decoder AppServicesRuntimesNixos
decodeAppServicesRuntimesNixos =
    Decode.map2 AppServicesRuntimesNixos
        (Decode.field "enable" Decode.bool)
        (Decode.field "deployOptions" (Decode.list decodeAppDeployOption))


{-| User facing NixOS option of the app, set in the NixOS configuration of
deployments.
-}
type alias AppDeployOption =
    { appDeployOption_name : String
    , appDeployOption_description : String
    }


decodeAppDeployOption : Decoder AppDeployOption
decodeAppDeployOption =
    Decode.map2 AppDeployOption
        (Decode.field "name" Decode.string)
        (Decode.field "description" Decode.string)


decodeAppContainer : Decoder AppServicesRuntimesContainer
decodeAppContainer =
    Decode.map AppServicesRuntimesContainer
        (Decode.field "enable" Decode.bool)


decodeAppNixos : Decoder AppServicesRuntimesNixos
decodeAppNixos =
    decodeAppServicesRuntimesNixos


type alias Ngi =
    { ngi_grants : NgiGrants
    }


decodeNgi : Decoder Ngi
decodeNgi =
    Decode.map Ngi
        (Decode.field "grants" decodeNgiGrants)


type alias NgiGrants =
    Dict NgiGrantName NgiSubgrants


type alias NgiGrantName =
    String


decodeNgiGrants : Decoder NgiGrants
decodeNgiGrants =
    Decode.dict (Decode.list Decode.string)


type alias NgiSubgrants =
    List NgiSubgrantName


type alias NgiSubgrantName =
    String


type AppRuntime
    = AppRuntime_Program
    | AppRuntime_Shell
    | AppRuntime_Container
    | AppRuntime_NixOS


hasAppRuntime : AppRuntime -> App -> Bool
hasAppRuntime appRuntime app =
    case appRuntime of
        AppRuntime_Program ->
            app.app_programs.appPrograms_runtimes.appProgramsRuntimes_program.enable

        AppRuntime_Shell ->
            app.app_programs.appPrograms_runtimes.appProgramsRuntimes_shell.enable

        AppRuntime_Container ->
            app.app_services.appServices_runtimes.appServicesRuntimes_container.enable

        AppRuntime_NixOS ->
            app.app_services.appServices_runtimes.appServicesRuntimes_nixos.enable


listAppRuntime : List AppRuntime
listAppRuntime =
    [ AppRuntime_Program
    , AppRuntime_Shell
    , AppRuntime_Container
    , AppRuntime_NixOS
    ]


listAppRuntimeAvailable : App -> List AppRuntime
listAppRuntimeAvailable app =
    [ if app.app_programs.appPrograms_runtimes.appProgramsRuntimes_program.enable then
        [ AppRuntime_Program ]

      else
        []
    , if app.app_programs.appPrograms_runtimes.appProgramsRuntimes_shell.enable then
        [ AppRuntime_Shell ]

      else
        []
    , if app.app_services.appServices_runtimes.appServicesRuntimes_container.enable then
        [ AppRuntime_Container ]

      else
        []
    , if app.app_services.appServices_runtimes.appServicesRuntimes_nixos.enable then
        [ AppRuntime_NixOS ]

      else
        []
    ]
        |> List.concat


showAppRuntime : AppRuntime -> String
showAppRuntime r =
    case r of
        AppRuntime_Program ->
            "Program"

        AppRuntime_Shell ->
            "Shell"

        AppRuntime_Container ->
            "Container"

        AppRuntime_NixOS ->
            "NixOS VM"


{-| Identifier of the runtime, used in URLs, element ids and docs anchors.
-}
showAppRuntimeId : AppRuntime -> String
showAppRuntimeId r =
    case r of
        AppRuntime_Program ->
            "program"

        AppRuntime_Shell ->
            "shell"

        AppRuntime_Container ->
            "container"

        AppRuntime_NixOS ->
            "nixos"


showAppRuntimeDescription : AppRuntime -> String
showAppRuntimeDescription r =
    case r of
        AppRuntime_Program ->
            "Run application natively on your system"

        AppRuntime_Shell ->
            "Run application within a shell environment"

        AppRuntime_Container ->
            "Run application in an OCI container"

        AppRuntime_NixOS ->
            "Run application in a NixOS system"


type alias AppLinks =
    { appLinks_docs : Maybe String
    , appLinks_source : Maybe String
    , appLinks_website : Maybe String
    }


decodeAppLinks : Decoder AppLinks
decodeAppLinks =
    Decode.map3 AppLinks
        (Decode.maybe (Decode.field "docs" Decode.string))
        (Decode.maybe (Decode.field "source" Decode.string))
        (Decode.maybe (Decode.field "website" Decode.string))


getAppProgramPackageNames : AppPrograms -> List String
getAppProgramPackageNames programs =
    let
        main =
            programs.appPrograms_mainPackage |> Maybe.map List.singleton |> Maybe.withDefault []
    in
    (main ++ programs.appPrograms_packages)
        |> List.map .drv_name
        |> List.sort
        |> deduplicate


deduplicate : List String -> List String
deduplicate =
    List.foldr
        (\x acc ->
            if List.member x acc then
                acc

            else
                x :: acc
        )
        []


{-| Names of the enabled resources, including the reverse proxy.
-}
getAppServicesResourceNames : AppServices -> List String
getAppServicesResourceNames services =
    Dict.keys services.appServices_resources
        ++ (if services.appServices_reverseProxy.appReverseProxy_enable then
                [ "reverse-proxy" ]

            else
                []
           )


{-| Endpoints exposed by the service components, resources and the reverse proxy,
sorted by port. Endpoints proxied by the reverse proxy are internal, hence not
included.
-}
getAppServicesEndpoints : AppServices -> List AppEndpoint
getAppServicesEndpoints services =
    ((services.appServices_components
        |> Dict.values
        |> List.concatMap .appComponent_endpoints
     )
        ++ (services.appServices_resources
                |> Dict.values
                |> List.concatMap .appResource_endpoints
           )
        ++ (if services.appServices_reverseProxy.appReverseProxy_enable then
                [ services.appServices_reverseProxy.appReverseProxy_endpoint ]

            else
                []
           )
    )
        |> List.filter (not << .appEndpoint_proxied)
        |> List.sortBy .appEndpoint_port


type alias Maintainer =
    { maintainer_name : String
    , maintainer_github : Maybe String
    , maintainer_email : Maybe String
    }


decodeMaintainer : Decoder Maintainer
decodeMaintainer =
    Decode.map3 Maintainer
        (Decode.field "name" Decode.string)
        (Decode.maybe (Decode.field "github" Decode.string))
        (Decode.maybe (Decode.field "email" Decode.string))
