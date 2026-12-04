module Main.Model exposing (..)

import Dict
import Main.Config exposing (..)
import Main.Config.App exposing (..)
import Main.Config.Pkg exposing (..)
import Main.Helpers.Nix exposing (..)
import Main.Model.Error exposing (..)
import Main.Model.Page exposing (..)
import Main.Model.Preferences exposing (..)
import Main.Model.Route exposing (..)


type alias Model =
    { model_config : Config
    , model_search : Search
    , model_page : Page
    , model_errors : List Error
    , model_preferences : Preferences
    , model_navbarExpanded : Bool
    , model_RecipeOptions : RecipeOptions
    , model_askFeedback : Bool
    , model_searchFocused : Bool
    , model_weeklySeed : Int
    , model_ephemeralSeed : Int
    , model_appsSortDropdownOpen : Bool
    , model_appsCategorySearch : String
    , model_appsCategoryDropdownOpen : Bool
    , model_appsCategorySearchIndex : Int
    , model_isLocalhost : Bool
    , -- The `podman run` command of the `forge-config-form` element of each container image.
      model_containerCommands : Dict.Dict String String
    }


type alias Search =
    String


defaultSearch : Search
defaultSearch =
    ""


type alias RecipeOptions =
    { recipeOptions_available : NixModuleOptions
    }


defaultRecipeOptions : RecipeOptions
defaultRecipeOptions =
    { recipeOptions_available = Dict.empty
    }
