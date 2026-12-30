{-# LANGUAGE OverloadedStrings #-}

module Main (main) where

import Control.Applicative (asum)
import Control.Concurrent (MVar, forkIO, modifyMVar, newMVar)
import Control.Concurrent.Chan (Chan, dupChan, newChan, readChan, writeChan)
import Control.Exception (bracket)
import Control.Monad (forever, void)
import Data.Aeson (Value, eitherDecode, encode)
import Data.Aeson.Types (FromJSON (..), ToJSON (..), object, parseEither, withObject, (.:), (.=))
import Data.Scientific (Scientific)
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.IO qualified as Text
import Data.Time (defaultTimeLocale, formatTime, getCurrentTime)
import Network.Socket (Family (AF_UNIX), SockAddr (SockAddrUnix), SocketType (Stream), close, connect, defaultProtocol, socket)
import Network.WebSockets (Connection, Headers, receiveData, runClientWithSocket)
import Network.WebSockets.Client (ClientApp)
import Network.WebSockets.Connection (ConnectionOptions, defaultConnectionOptions, sendTextData)
import System.Console.GetOpt (ArgDescr (ReqArg), ArgOrder (RequireOrder), OptDescr (..), getOpt, usageInfo)
import System.Directory (getHomeDirectory)
import System.Environment (getArgs)
import System.Exit (die)
import System.FilePath ((</>))

data Options = Options
    { optSock    :: FilePath
    , optTimeout :: Scientific
    , threadId, automationId, instructions :: Text
    }

getDefaultOptions :: IO Options
getDefaultOptions = do
    homeDir <- getHomeDirectory

    pure $ Options
        { optSock      = homeDir </> ".codex/app-server-control/app-server-control.sock"
        , optTimeout   = 15
        , threadId     = error "Missing thread option."
        , automationId = error "Missing automation id option."
        , instructions = error "Missing instructions option."
        }

optionDescrs :: [OptDescr (Options -> Options)]
optionDescrs =
    [ Option [] ["socket"]
        (ReqArg (\s o -> o { optSock = s }) "SOCKET")              "path to unix socket"
    , Option [] ["timeout"]
        (ReqArg (\t o -> o { optTimeout = read t }) "NUM")         "max NUM seconds timeout"
    , Option [] ["thread-id"]
        (ReqArg (\x o -> o { threadId = Text.pack x }) "ID")       "thread UUID to nudge"
    , Option [] ["automation-id"]
        (ReqArg (\x o -> o { automationId = Text.pack x }) "ID")   "automation id of this heartbeat"
    , Option [] ["instructions"]
        (ReqArg (\x o -> o { instructions = Text.pack x }) "TEXT") "text in heartbeat instructions"
    ]

data Client = Client
    { clientConn :: Connection
    , clientReqs :: MVar Int
    , clientResp :: Chan (Response Value)
    }

newClient :: Connection -> IO Client
newClient conn = do
    chan <- newChan
    reqs <- newMVar 1

    void $ forkIO $ forever $ do
        bs <- receiveData conn
        case eitherDecode bs of
            Right v -> case parseEither parseJSON v of
                Right r -> writeChan chan r
                -- Ignore notifications and server-initiated requests.
                Left _  -> pure ()
            Left e -> Text.putStrLn ("ignoring malformed message: " <> Text.pack e)

    pure $ Client conn reqs chan

data Request a = Request
    { requestId     :: Int
    , requestMethod :: Text
    , requestParams :: a
    }

instance (ToJSON a) => ToJSON (Request a) where
    toJSON r = object
        [ "id" .= requestId r
        , "method" .= requestMethod r
        , "params" .= requestParams r
        ]

callMethod :: ToJSON a => Client -> Text -> a -> IO Int
callMethod c m p = do
    n <- modifyMVar (clientReqs c) $ \n ->
        pure (succ n, n)

    sendTextData (clientConn c) $ encode $ Request n m p
    pure n

sendNotification :: Client -> Text -> IO ()
sendNotification c m =
    sendTextData (clientConn c) $ encode $ object ["method" .= m]

waitMethod :: ToJSON a => Client -> Text -> a -> IO Value
waitMethod c method params = do
    chan <- dupChan (clientResp c)
    n    <- callMethod c method params
    recv n chan
  where
    recv n chan = readChan chan >>= \case
        ResponseOk m r | n == m -> do
            Text.putStrLn (method <> ": ok")
            pure r
        ResponseError m e | n == m ->
            die (show (rpcErrorCode e) <> ": " <> Text.unpack (rpcErrorMessage e))
        _ -> recv n chan

data RpcError = RpcError
    { rpcErrorCode    :: Int
    , rpcErrorMessage :: Text
    }

instance FromJSON RpcError where
    parseJSON = withObject "error" $ \o -> RpcError
        <$> o .: "code"
        <*> o .: "message"

data Response a = ResponseOk Int a | ResponseError Int RpcError

instance (FromJSON a) => FromJSON (Response a) where
    parseJSON = withObject "response" $ \o -> do
        resId <- o .: "id"
        asum
            [ ResponseOk    resId <$> o .: "result"
            , ResponseError resId <$> o .: "error"
            ]

-- readMethod :: (ToJSON a, FromJSON b) => Client -> Text -> a -> IO b
-- readMethod c meth p = do
--     chan <- dupChan (clientResp c)
--     n    <- callMethod c meth p
--     recv n chan
--   where
--     recv n chan = readChan chan >>= \case
--         ResponseOk m x | n == m -> case fromJSON x of
--             Success r -> pure r
--             Error   e -> die e
--         ResponseError m e | n == m -> die e
--         _ -> recv n chan

runLocalUnixWS :: String -> ConnectionOptions -> Headers -> ClientApp a -> IO a
runLocalUnixWS path connOptions headers app = do
    sock <- socket AF_UNIX Stream defaultProtocol

    bracket
        (connect sock (SockAddrUnix path))
        (\() -> close sock) $ \() ->
            runClientWithSocket sock "localhost" "/" connOptions headers app

makeHeartbeat :: Options -> IO Text
makeHeartbeat opts = do
    t <- formatTime defaultTimeLocale "%Y-%m-%dT%H:%M:%SZ" <$> getCurrentTime

    pure . Text.unlines $
        [ "<heartbeat>"
        , "  <automation_id>" <> automationId opts <> "</automation_id>"
        , "  <current_time_iso>" <> Text.pack t <> "</current_time_iso>"
        , "  <instructions>"
        , instructions opts
        , "  </instructions>"
        , "</heartbeat>"
        ]

execHeartbeat :: Options -> IO ()
execHeartbeat opts =
    runLocalUnixWS (optSock opts) defaultConnectionOptions [] $ \conn -> do
        client <- newClient conn

        void $ waitMethod client "initialize" $ object
            [ "clientInfo" .= object
                [ "name"    .= ("codex-heartbeat" :: Text)
                , "title"   .= ("Codex Heartbeat" :: Text)
                , "version" .= ("3.3.3" :: Text)
                ]
            , "capabilities" .= object ["experimentalApi" .= True]
            ]

        sendNotification client "initialized"

        void $ waitMethod client "thread/resume" $ object
            [ "threadId"     .= threadId opts
            , "excludeTurns" .= True
            ]

        beat <- makeHeartbeat opts

        void $ waitMethod client "turn/start" $ object
            [ "threadId"    .= threadId opts
            , "input"       .= ([] :: [Value])
            , "turnTrigger" .= ("automation_heartbeat_scheduled" :: Text)
            , "additionalContext" .= object
                [ "automation_run" .= object
                    [ "kind"  .= ("untrusted" :: Text)
                    , "name"  .= ("automation_run" :: Text)
                    , "value" .= beat
                    ]
                -- , "heartbeat_instructions" .= object
                --     [ "kind"  .= ("application" :: Text)
                --     , "value" .= ("Run the scheduled heartbeat." :: Text)
                --     ]
                ]
            ]

main :: IO ()
main = do
    args     <- getArgs
    defaults <- getDefaultOptions

    case getOpt RequireOrder optionDescrs args of
        (setOpts, [], []) -> execHeartbeat $ foldr ($) defaults setOpts
        (_, _ : _, _)     -> die ("unexpected trailing argument\n" <> usage)
        (_, _, errors)    -> die (concat errors <> usage)
  where
    usage = usageInfo
        "Usage: codex-heartbeat [options] --thread-id <ID> --automation-id <ID> --instructions <TEXT>"
        optionDescrs
