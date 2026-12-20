module Main.Model.Route exposing (..)

import AppUrl exposing (AppUrl, QueryParameters)
import Dict
import List.Extra as List
import Main.Config.App exposing (..)
import Main.Config.Pkg exposing (..)
import Main.Helpers.List as List
import Main.Helpers.Nix exposing (..)
import Main.Model.Error exposing (..)
import Main.Model.Preferences exposing (..)
import Set exposing (Set)
import String


{-| Description: a route is an address.
It is visible and usually shareable in the Web browser's URL bar.

Warning(security): it must not contain secret or sensitive data.

-}
type Route
    = Route_App RouteApp
    | Route_Apps RouteApps
    | Route_Pkgs RoutePkgs
    | Route_RecipeOptions RouteRecipeOptions


type alias RouteApp =
    { routeApp_name : AppName
    , routeApp_runShown : Bool
    , routeApp_deployShown : Bool
    , routeApp_iconShown : Bool

    -- The index of the screenshot shown in full size.
    , routeApp_screenshotShown : Maybe Int

    -- `Nothing` means to select the first available `AppRuntime`.
    -- The selected `AppRuntime` will then be in `pageApp_runtime`
    , routeApp_runRuntime : Maybe AppRuntime
    , routeApp_deployTarget : DeployTarget
    , routeApp_focus : Maybe RouteAppFocus
    }


defaultRouteApp : RouteApp
defaultRouteApp =
    { routeApp_name = ""
    , routeApp_runShown = False
    , routeApp_deployShown = False
    , routeApp_iconShown = False
    , routeApp_screenshotShown = Nothing
    , routeApp_runRuntime = Nothing
    , routeApp_deployTarget = DeployTarget_BareMetal
    , routeApp_focus = Nothing
    }


type DeployTarget
    = DeployTarget_BareMetal
    | DeployTarget_Hetzner


listDeployTarget : List DeployTarget
listDeployTarget =
    [ DeployTarget_BareMetal
    , DeployTarget_Hetzner
    ]


showDeployTarget : DeployTarget -> String
showDeployTarget x =
    case x of
        DeployTarget_BareMetal ->
            "Bare metal"

        DeployTarget_Hetzner ->
            "Hetzner Cloud"


showDeployTargetId : DeployTarget -> String
showDeployTargetId x =
    case x of
        DeployTarget_BareMetal ->
            "bare-metal"

        DeployTarget_Hetzner ->
            "hetzner"


type RouteAppFocus
    = RouteAppFocus_Resources
    | RouteAppFocus_Grants
    | RouteAppFocus_Configuration
    | RouteAppFocus_Maintainers


showRouteAppFocus : RouteAppFocus -> String
showRouteAppFocus x =
    case x of
        RouteAppFocus_Resources ->
            "resources"

        RouteAppFocus_Grants ->
            "grants"

        RouteAppFocus_Configuration ->
            "configuration"

        RouteAppFocus_Maintainers ->
            "maintainers"


type alias RouteApps =
    { routeApps_category : Maybe String
    , routeApps_type : Maybe AppType
    , routeApps_search : String
    , routeApps_pagination : RoutePagination
    }


defaultRouteApps : RouteApps
defaultRouteApps =
    { routeApps_category = Nothing
    , routeApps_type = Nothing
    , routeApps_search = ""
    , routeApps_pagination = defaultRoutePagination
    }


type alias RoutePkgs =
    { routePkgs_search : String
    , routePkgs_focus : Maybe RoutePkgsFocus
    , routePkgs_pagination : RoutePagination
    }


defaultRoutePkgs : RoutePkgs
defaultRoutePkgs =
    { routePkgs_search = ""
    , routePkgs_focus = Nothing
    , routePkgs_pagination = defaultRoutePagination
    }


type RoutePkgsFocus
    = RoutePkgsFocus_Pkg PkgName


showRoutePkgsFocus : RoutePkgsFocus -> String
showRoutePkgsFocus x =
    case x of
        RoutePkgsFocus_Pkg s ->
            s


type alias RouteRecipeOptions =
    { routeRecipeOptions_searchPattern : String
    , routeRecipeOptions_focus : Maybe RouteRecipeOptionsFocus
    , routeRecipeOptions_scope : NixAttrPath
    , routeRecipeOptions_unfolds : Set NixAttrPath
    , routeRecipeOptions_pagination : RoutePagination
    }


type RouteRecipeOptionsFocus
    = RouteRecipeOptionsFocus_Option NixAttrPath


showRouteRecipeOptionsFocus : RouteRecipeOptionsFocus -> String
showRouteRecipeOptionsFocus x =
    case x of
        RouteRecipeOptionsFocus_Option s ->
            s |> joinNixAttrPath


defaultRouteRecipeOptions : RouteRecipeOptions
defaultRouteRecipeOptions =
    { routeRecipeOptions_searchPattern = ""
    , routeRecipeOptions_unfolds =
        Set.fromList
            [ [ "forge" ]
            , [ "forge", "apps" ]
            , [ "forge", "pkgs" ]
            ]
    , routeRecipeOptions_scope = []
    , routeRecipeOptions_focus = Nothing
    , routeRecipeOptions_pagination = defaultRoutePagination
    }


type alias RoutePagination =
    { routePagination_current : Maybe Int
    , routePagination_MaxSize : Maybe Int
    }


defaultRoutePagination : RoutePagination
defaultRoutePagination =
    { routePagination_current = Nothing
    , routePagination_MaxSize = Nothing
    }


appUrlToRoutePagination : AppUrl -> RoutePagination
appUrlToRoutePagination url =
    { routePagination_current =
        url.queryParameters
            |> Dict.get "page"
            |> Maybe.andThen List.head
            |> Maybe.andThen String.toInt
            |> Maybe.andThen
                (\p ->
                    if p < 1 then
                        Nothing

                    else
                        Just p
                )
    , routePagination_MaxSize =
        url.queryParameters
            |> Dict.get "page-size"
            |> Maybe.andThen List.head
            |> Maybe.andThen String.toInt
            |> Maybe.andThen
                (\p ->
                    if p < 1 then
                        Nothing

                    else
                        Just p
                )
    }


routePaginationToQueryParameters : RoutePagination -> QueryParameters
routePaginationToQueryParameters routePagination =
    List.concat
        [ case routePagination.routePagination_current of
            Nothing ->
                []

            Just 1 ->
                []

            Just p ->
                [ ( "page", [ p |> String.fromInt ] ) ]
        , case routePagination.routePagination_MaxSize of
            Nothing ->
                []

            Just p ->
                [ ( "page-size", [ p |> String.fromInt ] ) ]
        ]
        |> Dict.fromList


{-| BUILD TIME CONFIG:
replaced with deployment root in github workflow script eg. "/forge/"
-}
deployRoot : String
deployRoot =
    ":baseUrl"


deployPath : List String
deployPath =
    deployRoot
        |> String.split "/"
        |> List.filter (\seg -> seg /= "" && seg /= ":" ++ "baseUrl")


appUrlToRouteAppsType : AppUrl -> Maybe AppType
appUrlToRouteAppsType url =
    url.queryParameters
        |> Dict.get "t"
        |> Maybe.andThen List.head
        |> Maybe.andThen readAppTypeId


appUrlToRoute : AppUrl -> Result ErrorRoute Route
appUrlToRoute url =
    case url.path |> List.drop (List.length deployPath) of
        [] ->
            Ok <|
                Route_Apps
                    { routeApps_category = url.queryParameters |> Dict.get "c" |> Maybe.andThen List.uncons |> Maybe.map Tuple.first
                    , routeApps_type = url |> appUrlToRouteAppsType
                    , routeApps_search = ""
                    , routeApps_pagination = url |> appUrlToRoutePagination
                    }

        [ "app", appName ] ->
            Ok <|
                Route_App <|
                    case url.fragment of
                        Just "run-program" ->
                            { defaultRouteApp
                                | routeApp_name = appName
                                , routeApp_runShown = True
                                , routeApp_runRuntime = Just AppRuntime_Program
                            }

                        Just "run-shell" ->
                            { defaultRouteApp
                                | routeApp_name = appName
                                , routeApp_runShown = True
                                , routeApp_runRuntime = Just AppRuntime_Shell
                            }

                        Just "run-container" ->
                            { defaultRouteApp
                                | routeApp_name = appName
                                , routeApp_runShown = True
                                , routeApp_runRuntime = Just AppRuntime_Container
                            }

                        Just "run-nixos" ->
                            { defaultRouteApp
                                | routeApp_name = appName
                                , routeApp_runShown = True
                                , routeApp_runRuntime = Just AppRuntime_NixOS
                            }

                        Just "run" ->
                            { defaultRouteApp
                                | routeApp_name = appName
                                , routeApp_runShown = True
                            }

                        Just "deploy-bare-metal" ->
                            { defaultRouteApp
                                | routeApp_name = appName
                                , routeApp_deployShown = True
                                , routeApp_deployTarget = DeployTarget_BareMetal
                            }

                        Just "deploy-hetzner" ->
                            { defaultRouteApp
                                | routeApp_name = appName
                                , routeApp_deployShown = True
                                , routeApp_deployTarget = DeployTarget_Hetzner
                            }

                        Just "icon" ->
                            { defaultRouteApp
                                | routeApp_name = appName
                                , routeApp_iconShown = True
                            }

                        Just focusId ->
                            { defaultRouteApp
                                | routeApp_name = appName
                                , routeApp_runShown = False
                                , routeApp_screenshotShown = screenshotOfFragment focusId
                                , routeApp_focus =
                                    case focusId of
                                        "resources" ->
                                            Just RouteAppFocus_Resources

                                        "grants" ->
                                            Just RouteAppFocus_Grants

                                        "configuration" ->
                                            Just RouteAppFocus_Configuration

                                        "maintainers" ->
                                            Just RouteAppFocus_Maintainers

                                        _ ->
                                            Nothing
                            }

                        Nothing ->
                            { defaultRouteApp
                                | routeApp_name = appName
                                , routeApp_runShown = False
                            }

        [ "apps" ] ->
            Ok <|
                Route_Apps <|
                    let
                        cat =
                            url.queryParameters |> Dict.get "c" |> Maybe.andThen List.uncons |> Maybe.map Tuple.first

                        search =
                            url.queryParameters |> Dict.get "q" |> Maybe.andThen List.uncons |> Maybe.map Tuple.first |> Maybe.withDefault ""
                    in
                    { routeApps_category = cat
                    , routeApps_type = url |> appUrlToRouteAppsType
                    , routeApps_search = search
                    , routeApps_pagination = url |> appUrlToRoutePagination
                    }

        [ "pkgs" ] ->
            Ok <|
                Route_Pkgs <|
                    case url.queryParameters |> Dict.get "q" |> Maybe.andThen List.uncons of
                        Nothing ->
                            { defaultRoutePkgs
                                | routePkgs_search = ""
                                , routePkgs_pagination = url |> appUrlToRoutePagination
                                , routePkgs_focus =
                                    url.fragment
                                        |> Maybe.map
                                            (\fragment ->
                                                case fragment of
                                                    pkgName ->
                                                        RoutePkgsFocus_Pkg pkgName
                                            )
                            }

                        Just ( q, _ ) ->
                            { defaultRoutePkgs | routePkgs_search = q }

        [ "recipe", "options" ] ->
            Ok <|
                let
                    scope =
                        url.queryParameters
                            |> Dict.get "s"
                            |> Maybe.andThen List.head
                            |> Maybe.withDefault ""
                            |> splitNixAttrId

                    focus =
                        url.fragment
                            |> Maybe.map
                                (\fragment ->
                                    case fragment of
                                        optionId ->
                                            RouteRecipeOptionsFocus_Option (optionId |> splitNixAttrId)
                                )

                    unfolds =
                        url.queryParameters
                            |> Dict.get "p"
                            |> Maybe.withDefault []
                            |> List.map splitNixAttrId
                            |> Set.fromList
                in
                Route_RecipeOptions
                    { routeRecipeOptions_searchPattern =
                        url.queryParameters
                            |> Dict.get "q"
                            |> Maybe.andThen List.head
                            |> Maybe.withDefault ""
                    , routeRecipeOptions_scope = scope
                    , routeRecipeOptions_unfolds = unfolds
                    , routeRecipeOptions_pagination = url |> appUrlToRoutePagination
                    , routeRecipeOptions_focus = focus
                    }

        _ ->
            Err (ErrorRoute_Unknown url)


routeToAppUrl : Route -> AppUrl
routeToAppUrl route =
    case route of
        Route_App routeApp ->
            { path = deployPath ++ [ "app", routeApp.routeApp_name ]
            , queryParameters = Dict.empty
            , fragment =
                if routeApp.routeApp_runShown then
                    Just
                        ("run"
                            ++ (case routeApp.routeApp_runRuntime of
                                    Nothing ->
                                        ""

                                    Just output ->
                                        "-" ++ showAppRuntimeId output
                               )
                        )

                else if routeApp.routeApp_deployShown then
                    Just ("deploy-" ++ showDeployTargetId routeApp.routeApp_deployTarget)

                else if routeApp.routeApp_iconShown then
                    Just "icon"

                else
                    case routeApp.routeApp_screenshotShown of
                        Just index ->
                            Just (screenshotFragmentPrefix ++ String.fromInt (index + 1))

                        Nothing ->
                            routeApp.routeApp_focus
                                |> Maybe.map showRouteAppFocus
            }

        Route_Apps routeApps ->
            let
                searchParam =
                    case routeApps.routeApps_search of
                        "" ->
                            []

                        q ->
                            [ ( "q", [ q ] ) ]

                catParam =
                    case routeApps.routeApps_category of
                        Nothing ->
                            []

                        Just c ->
                            [ ( "c", [ c ] ) ]

                typeParam =
                    case routeApps.routeApps_type of
                        Nothing ->
                            []

                        Just t ->
                            [ ( "t", [ showAppTypeId t ] ) ]

                queryParams =
                    (searchParam ++ catParam ++ typeParam)
                        |> Dict.fromList
                        |> Dict.union (routePaginationToQueryParameters routeApps.routeApps_pagination)
            in
            { path =
                deployPath
                    ++ (if Dict.isEmpty queryParams then
                            []

                        else
                            [ "apps" ]
                       )
            , queryParameters = queryParams
            , fragment = Nothing
            }

        Route_Pkgs routePkgs ->
            { path = deployPath ++ [ "pkgs" ]
            , queryParameters =
                [ ( "q"
                  , case routePkgs.routePkgs_search of
                        "" ->
                            []

                        q ->
                            [ q ]
                  )
                ]
                    |> Dict.fromList
                    |> Dict.union (routePaginationToQueryParameters routePkgs.routePkgs_pagination)
            , fragment =
                routePkgs.routePkgs_focus
                    |> Maybe.map
                        (\focus ->
                            case focus of
                                RoutePkgsFocus_Pkg s ->
                                    s
                        )
            }

        Route_RecipeOptions routeRecipe ->
            { path = deployPath ++ [ "recipe", "options" ]
            , queryParameters =
                let
                    unfolds : Set NixAttrPath
                    unfolds =
                        routeRecipe.routeRecipeOptions_unfolds
                            |> Set.remove routeRecipe.routeRecipeOptions_scope
                            |> (case routeRecipe.routeRecipeOptions_focus of
                                    Just (RouteRecipeOptionsFocus_Option optionPath) ->
                                        Set.remove optionPath

                                    _ ->
                                        identity
                               )

                    unfoldsWithoutAncestors : Set NixAttrPath
                    unfoldsWithoutAncestors =
                        unfolds
                            |> Set.toList
                            |> List.foldl
                                (\optionPath acc ->
                                    Set.diff acc
                                        (optionPath
                                            |> List.dropLast
                                            |> Maybe.withDefault []
                                            |> List.inits
                                            |> Set.fromList
                                        )
                                )
                                unfolds
                in
                [ ( "p"
                  , case unfoldsWithoutAncestors |> Set.toList of
                        [] ->
                            []

                        xs ->
                            xs |> List.map joinNixAttrPath
                  )
                , ( "q"
                  , case routeRecipe.routeRecipeOptions_searchPattern of
                        "" ->
                            []

                        q ->
                            [ q ]
                  )
                , ( "s"
                  , case routeRecipe.routeRecipeOptions_scope |> List.filter ((/=) "") of
                        [] ->
                            []

                        xs ->
                            [ xs |> joinNixAttrPath ]
                  )
                ]
                    |> Dict.fromList
                    |> Dict.union (routePaginationToQueryParameters routeRecipe.routeRecipeOptions_pagination)
            , fragment =
                routeRecipe.routeRecipeOptions_focus
                    |> Maybe.map
                        (\focus ->
                            case focus of
                                RouteRecipeOptionsFocus_Option s ->
                                    s |> joinNixAttrPath
                        )
            }


routeToString : Route -> String
routeToString =
    routeToAppUrl >> AppUrl.toString


{-| The fragment of a screenshot URL is `screenshot-1` for the first screenshot.
-}
screenshotFragmentPrefix : String
screenshotFragmentPrefix =
    "screenshot-"


screenshotOfFragment : String -> Maybe Int
screenshotOfFragment fragment =
    if String.startsWith screenshotFragmentPrefix fragment then
        fragment
            |> String.dropLeft (String.length screenshotFragmentPrefix)
            |> String.toInt
            |> Maybe.andThen
                (\number ->
                    if number >= 1 then
                        Just (number - 1)

                    else
                        Nothing
                )

    else
        Nothing
