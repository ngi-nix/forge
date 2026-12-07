port module ValidateConfig exposing (main)

import Json.Decode as Decode
import Main.Config exposing (decodeConfig)
import Main.Helpers.Nix exposing (decodeNixModuleOptions)
import Platform


port reportValidation : ResultMessage -> Cmd msg


type alias ResultMessage =
    { ok : Bool
    , error : String
    }


type alias Flags =
    { config : Decode.Value
    , options : Decode.Value
    }


main : Program Flags () ()
main =
    Platform.worker
        { init = init
        , update = \_ model -> ( model, Cmd.none )
        , subscriptions = \_ -> Sub.none
        }


init : Flags -> ( (), Cmd () )
init flags =
    let
        result =
            case Decode.decodeValue decodeConfig flags.config of
                Err err ->
                    Err ("forge-config.json decode failed:\n" ++ Decode.errorToString err)

                Ok _ ->
                    case Decode.decodeValue decodeNixModuleOptions flags.options of
                        Err err ->
                            Err ("forge-options.json decode failed:\n" ++ Decode.errorToString err)

                        Ok _ ->
                            Ok ()
    in
    case result of
        Ok () ->
            ( (), reportValidation { ok = True, error = "" } )

        Err msg ->
            ( (), reportValidation { ok = False, error = msg } )
