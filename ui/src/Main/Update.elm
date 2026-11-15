module Main.Update exposing (..)

import Browser.Dom as Dom
import Dict
import File.Download
import List.Extra as List
import Main.Config exposing (..)
import Main.Config.App exposing (..)
import Main.Helpers.Cmd as Cmd
import Main.Helpers.Nix exposing (..)
import Main.Model exposing (..)
import Main.Model.Error exposing (..)
import Main.Model.Page exposing (..)
import Main.Model.Preferences exposing (..)
import Main.Model.Route exposing (..)
import Main.Ports.Clipboard as Clipboard
import Main.Ports.Navigation
import Main.Ports.SmoothScroll exposing (..)
import Main.Ports.Wasi as Wasi
import Main.Update.Config exposing (..)
import Main.Update.Focus exposing (..)
import Main.Update.Route exposing (..)
import Main.Update.Search exposing (..)
import Main.Update.Types exposing (..)
import Navigation
import Task


update : Update -> Updater
update upd modelInit =
    let
        model =
            { modelInit | model_errors = [] }
    in
    case upd of
        Update_Chain ups ->
            let
                chain up ( model1, cmds1 ) =
                    let
                        ( model2, cmds2 ) =
                            update up model1
                    in
                    ( { model2 | model_errors = model1.model_errors ++ model2.model_errors }
                    , Cmd.batch [ cmds1, cmds2 ]
                    )
            in
            ups |> List.foldl chain ( { model | model_errors = [] }, Cmd.none )

        Update_Navigation event ->
            case event.appUrl |> appUrlToRoute of
                Err err ->
                    ( { model | model_errors = [ Error_Route err ] }
                    , Cmd.none
                    )

                Ok route ->
                    model |> updateRoute route

        Update_Route route ->
            ( model
            , Navigation.pushUrl Main.Ports.Navigation.navCmd (route |> routeToAppUrl)
            )

        Update_RouteWithoutNavigation route ->
            model |> updateRoute route

        Update_RouteWithoutHistory route ->
            let
                ( newModel, routeCmd ) =
                    updateRoute route model

                navCmd =
                    Navigation.replaceUrl Main.Ports.Navigation.navCmd (route |> routeToAppUrl)
            in
            ( newModel
            , Cmd.batch [ routeCmd, navCmd ]
            )

        Update_CopyToClipboard code ->
            ( model
            , Clipboard.copyToClipboard code
            )

        Update_DownloadFile { filename, content } ->
            ( model
            , File.Download.string filename "text/plain" content
            )

        Update_SetPreferences prefs ->
            ( { model | model_preferences = prefs }
            , setPreferences prefs
            )

        Update_ShuffleApps ->
            ( { model | model_ephemeralSeed = model.model_ephemeralSeed + 1 }, Cmd.none )

        Update_ToggleAppsSortDropdown ->
            ( { model | model_appsSortDropdownOpen = not model.model_appsSortDropdownOpen }, Cmd.none )

        Update_CategorySearch text ->
            ( { model | model_appsCategorySearch = text, model_appsCategorySearchIndex = 0 }, Cmd.none )

        Update_CategorySearchMove delta ->
            let
                allCategories =
                    model.model_config.config_apps
                        |> Dict.values
                        |> List.concatMap .app_categories
                        |> List.unique
                        |> List.sort

                filteredCategories =
                    if model.model_appsCategorySearch == "" then
                        allCategories

                    else
                        allCategories |> List.filter (categoryMatchesSearch model.model_appsCategorySearch model.model_config.config_categories)

                filteredCount =
                    List.length filteredCategories + 1

                newIndex =
                    clamp 0 (max 0 (filteredCount - 1)) (model.model_appsCategorySearchIndex + delta)

                finalList =
                    if model.model_appsCategorySearch == "" then
                        Nothing :: List.map Just filteredCategories

                    else
                        List.map Just filteredCategories ++ [ Nothing ]

                selectedCat =
                    finalList
                        |> List.drop newIndex
                        |> List.head
                        |> Maybe.withDefault Nothing

                testId =
                    case selectedCat of
                        Nothing ->
                            "category-filter-All"

                        Just c ->
                            "category-filter-" ++ c
            in
            ( { model | model_appsCategorySearchIndex = newIndex }
            , Main.Ports.SmoothScroll.scrollIntoView testId
            )

        Update_CategorySearchSelect ->
            let
                allCategories =
                    model.model_config.config_apps
                        |> Dict.values
                        |> List.concatMap .app_categories
                        |> List.unique
                        |> List.sort

                filteredCategories =
                    if model.model_appsCategorySearch == "" then
                        allCategories

                    else
                        allCategories |> List.filter (categoryMatchesSearch model.model_appsCategorySearch model.model_config.config_categories)

                -- Recreate the view's list order to find the selected item
                finalList =
                    if model.model_appsCategorySearch == "" then
                        Nothing :: List.map Just filteredCategories

                    else
                        List.map Just filteredCategories ++ [ Nothing ]

                selectedCat =
                    finalList
                        |> List.drop model.model_appsCategorySearchIndex
                        |> List.head
                        |> Maybe.withDefault Nothing
            in
            update (Update_Chain [ Update_CategoryFilter selectedCat, Update_ToggleAppsCategoryDropdown, Update_CategorySearch "" ]) model

        Update_ToggleAppsCategoryDropdown ->
            let
                isOpen =
                    not model.model_appsCategoryDropdownOpen

                cmd =
                    if isOpen then
                        Task.attempt Update_FocusResult (Dom.focus "category-search-input")

                    else
                        Cmd.none

                currentCat =
                    case model.model_page of
                        Page_Apps pageApps ->
                            pageApps.pageApps_route.routeApps_category

                        _ ->
                            Nothing

                allCategories =
                    model.model_config.config_apps
                        |> Dict.values
                        |> List.concatMap .app_categories
                        |> List.unique
                        |> List.sort

                finalList =
                    Nothing :: List.map Just allCategories

                selectedIndex =
                    if isOpen && model.model_appsCategorySearch == "" then
                        List.elemIndex currentCat finalList |> Maybe.withDefault 0

                    else
                        model.model_appsCategorySearchIndex

                -- If the dropdown is opening, we also want to instantly scroll to the selected item
                -- We can batch the focus command and the scroll command
                testIdToScroll =
                    case currentCat of
                        Nothing ->
                            "category-filter-All"

                        Just c ->
                            "category-filter-" ++ c

                finalCmd =
                    if isOpen then
                        Cmd.batch [ cmd, Main.Ports.SmoothScroll.scrollIntoView testIdToScroll ]

                    else
                        cmd
            in
            ( { model
                | model_appsCategoryDropdownOpen = isOpen
                , model_appsCategorySearchIndex = selectedIndex
              }
            , finalCmd
            )

        Update_Blur id ->
            ( model, Task.attempt Update_FocusResult (Dom.blur id) )

        Update_DismissFeedback ->
            ( { model | model_askFeedback = False }, Cmd.none )

        Update_CycleTheme ->
            let
                preferences =
                    model.model_preferences
            in
            model
                |> update
                    (Update_SetPreferences
                        { preferences
                            | preferences_theme =
                                cyclePreferencesTheme model.model_preferences.preferences_theme
                        }
                    )

        Update_ToggleNavBar ->
            ( { model | model_navbarExpanded = not model.model_navbarExpanded }, Cmd.none )

        Update_SearchFocus focused ->
            ( { model | model_searchFocused = focused }, Cmd.none )

        Update_Search search ->
            if
                -- Delay the search on `Page`s not already displaying search results
                -- when the search was empty (resp. becomes empty),
                -- which is triggered by `Update_Search input.key` (resp. `Update_Search ""`)
                -- in the `Update_AmbientKeyPress` case.
                not (isPageSearch model.model_page)
                    && (model.model_search == "" || search == "")
            then
                ( { model | model_search = search }
                , Cmd.none
                )

            else
                -- Otherwise always show search results immediately.
                { model | model_search = search }
                    |> update (Update_Route (routeSearch model search))

        Update_CategoryFilter category ->
            let
                newRoute =
                    case model.model_page of
                        Page_Apps pageApps ->
                            let
                                routeApps =
                                    pageApps.pageApps_route
                            in
                            Route_Apps { routeApps | routeApps_category = category, routeApps_pagination = defaultRoutePagination }

                        _ ->
                            Route_Apps { defaultRouteApps | routeApps_category = category }
            in
            update (Update_Route newRoute) model

        Update_AmbientKeyPress input ->
            if input.key == "Escape" then
                model
                    |> update (Update_Search "")
                    |> Cmd.append (Task.attempt Update_FocusResult (Dom.blur "main-search-bar"))

            else if not input.focusedTyping && not input.hasModifier then
                if model.model_appsCategoryDropdownOpen then
                    if input.key == "/" then
                        ( model
                        , Task.attempt Update_FocusResult (Dom.focus "category-search-input")
                        )

                    else if (String.length input.key == 1) && (input.key |> String.all Char.isAlphaNum) then
                        let
                            ( newModel, cmd ) =
                                update (Update_CategorySearch input.key) model
                        in
                        ( newModel
                        , Cmd.batch
                            [ cmd
                            , Task.attempt Update_FocusResult (Dom.focus "category-search-input")
                            ]
                        )

                    else
                        ( model, Cmd.none )

                else if input.key == "/" then
                    ( model
                    , Task.attempt Update_FocusResult (Dom.focus "main-search-bar")
                    )

                else if (String.length input.key == 1) && (input.key |> String.all Char.isAlphaNum) then
                    { model | model_search = "" }
                        |> update (Update_Search input.key)
                        |> Cmd.append (Task.attempt Update_FocusResult (Dom.focus "main-search-bar"))

                else
                    ( model, Cmd.none )

            else
                ( model, Cmd.none )

        Update_Focus id ->
            ( model
            , Task.attempt Update_FocusResult (Dom.focus id)
            )

        Update_FocusResult _ ->
            -- Dom.focus and Dom.blur return a Result.
            -- We don't need to do anything if they succeed or fail.
            ( model, Cmd.none )

        Update_ScrollRow rowId direction ->
            ( model
            , scrollRow { id = rowId, direction = direction }
            )

        Update_Config res ->
            case res of
                Ok config ->
                    ( { model | model_config = config }
                    , Cmd.none
                    )

                Err err ->
                    ( { model | model_errors = [ Error_Http err ] }
                    , Cmd.none
                    )

        Update_RecipeOptions res ->
            case res of
                Ok options ->
                    ( { model
                        | model_RecipeOptions =
                            { recipeOptions_available = options
                            }
                      }
                    , Cmd.none
                    )

                Err err ->
                    ( { model | model_errors = [ Error_Http err ] }
                    , Cmd.none
                    )

        Update_NoOp ->
            ( model, Cmd.none )

        Update_BrowserRunArgs app args ->
            let
                run =
                    getBrowserRun model app
            in
            ( { model | model_browserRun = { run | browserRun_args = args } }, Cmd.none )

        Update_BrowserRunStdin app stdin ->
            let
                run =
                    getBrowserRun model app
            in
            ( { model | model_browserRun = { run | browserRun_stdin = stdin } }, Cmd.none )

        Update_BrowserRunStart app ->
            let
                run =
                    getBrowserRun model app
            in
            ( { model | model_browserRun = { run | browserRun_output = [], browserRun_status = BrowserRunStatus_Running } }
            , Wasi.runWasi
                { url = appWasmUrl app
                , program = app.app_programs.appPrograms_runtimes.appProgramsRuntimes_browser.wasmProgram
                , args = run.browserRun_args
                , stdin = run.browserRun_stdin
                , workdir = Wasi.workdir app run
                }
            )

        Update_BrowserRunStop ->
            ( model, Wasi.stopWasi () )

        Update_BrowserRunAddFiles app files ->
            let
                run =
                    getBrowserRun model app
            in
            ( { model | model_browserRun = run }
            , Wasi.addWasiFiles { workdir = Wasi.workdir app run, files = files }
            )

        Update_BrowserRunRemoveFile app name ->
            let
                run =
                    getBrowserRun model app
            in
            ( { model | model_browserRun = run }
            , Wasi.removeWasiFile { workdir = Wasi.workdir app run, name = name }
            )

        Update_BrowserRunEvent value ->
            ( { model | model_browserRun = Wasi.applyWasiEvent value model.model_browserRun }, Cmd.none )

        Update_Updater up ->
            model |> up
