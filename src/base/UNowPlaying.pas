{* UltraStar Deluxe - Karaoke Game
 *
 * UltraStar Deluxe is the legal property of its developers, whose names
 * are too numerous to list here. Please refer to the COPYRIGHT
 * file distributed with this source distribution.
 *
 * This program is free software; you can redistribute it and/or
 * modify it under the terms of the GNU General Public License
 * as published by the Free Software Foundation; either version 2
 * of the License, or (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program; see the file COPYING. If not, write to
 * the Free Software Foundation, Inc., 51 Franklin Street, Fifth Floor,
 * Boston, MA 02110-1301, USA.
 *}

unit UNowPlaying;

{ Writes the song that is currently shown (sing screen or jukebox) to
  "en-cours.json" in the game's user folder, so that a small local web page
  can show it live to the guests' phones. The file is removed when the
  sing screen or the jukebox is left. }

interface

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

{$I switches.inc}

uses
  USong;

type
  TNowPlayingSongs = array of TSong;

  // state of the jukebox, shown on the remote control page
  TNowPlayingJukebox = record
    Upcoming:     TNowPlayingSongs; // the next songs of the list
    Total:        integer;          // number of songs in the list
    Paused:       boolean;
    HasNext:      boolean;          // "next song" is possible
    HasVocals:    boolean;          // the song has a separate vocals track
    VocalsVolume: integer;          // percent
  end;

{ NowPlayingSet is used by the sing screen, NowPlayingSetJukebox by the jukebox.
  The file is only rewritten when its content changes, so this can be
  called often. }
procedure NowPlayingSet(Song: TSong; const Mode: UTF8String);
procedure NowPlayingSetJukebox(Song: TSong; const State: TNowPlayingJukebox);
procedure NowPlayingClear;

{ S as a JSON string, with its quotes }
function JsonStr(const S: UTF8String): UTF8String;

implementation

uses
  Classes,
  SysUtils,
  Math,
  UPath,
  UPlatform,
  UPlaylist,
  ULog;

var
  LastJson: UTF8String = '';

function NowPlayingFile: IPath;
begin
  Result := Platform.GetGameUserPath.Append('en-cours.json');
end;

function JsonStr(const S: UTF8String): UTF8String;
var
  I: integer;
  C: AnsiChar;
begin
  Result := '"';
  for I := 1 to Length(S) do
  begin
    C := S[I];
    case C of
      '"':  Result := Result + '\"';
      '\':  Result := Result + '\\';
      #8:   Result := Result + '\b';
      #9:   Result := Result + '\t';
      #10:  Result := Result + '\n';
      #12:  Result := Result + '\f';
      #13:  Result := Result + '\r';
      #0..#7, #11, #14..#31:
            Result := Result + '\u00' + IntToHex(Ord(C), 2);
    else
      Result := Result + C;
    end;
  end;
  Result := Result + '"';
end;

function SongJson(Song: TSong): UTF8String;
begin
  Result := '{"artiste":' + JsonStr(Song.Artist) +
            ',"titre":' + JsonStr(SongListTitle(Song)) +
            ',"duo":' + BoolToStr(Song.isDuet, 'true', 'false') + '}';
end;

{ Extra: more JSON members, each one starting with a comma }
procedure WriteSong(Song: TSong; const Mode, Extra: UTF8String; const Upcoming: TNowPlayingSongs; Total: integer);
var
  Json, List: UTF8String;
  Stream: TStream;
  Folder, FileName: UTF8String;
  I: integer;
begin
  if Song = nil then
    Exit;
  try
    Folder := '';
    FileName := '';
    if Assigned(Song.Path) then
      Folder := Song.Path.ToUTF8;
    if Assigned(Song.FileName) then
      FileName := Song.FileName.ToUTF8;
    List := '';
    for I := 0 to High(Upcoming) do
      if Upcoming[I] <> nil then
      begin
        if List <> '' then
          List := List + ',';
        List := List + SongJson(Upcoming[I]);
      end;
    Json := '{"artiste":' + JsonStr(Song.Artist) +
            ',"titre":' + JsonStr(SongListTitle(Song)) +
            ',"duo":' + BoolToStr(Song.isDuet, 'true', 'false') +
            ',"mode":' + JsonStr(Mode) +
            ',"dossier":' + JsonStr(Folder) +
            ',"fichier":' + JsonStr(FileName) +
            Extra +
            ',"total":' + IntToStr(Max(Total, 0)) +
            ',"a_suivre":[' + List + ']}';
    if (Json = LastJson) and NowPlayingFile.IsFile then
      Exit;
    Stream := TBinaryFileStream.Create(NowPlayingFile, fmCreate);
    try
      if Length(Json) > 0 then
        Stream.WriteBuffer(Json[1], Length(Json));
    finally
      Stream.Free;
    end;
    LastJson := Json;
  except
    on E: Exception do
      Log.LogWarn('Could not write en-cours.json: ' + E.Message, 'UNowPlaying');
  end;
end;

procedure NowPlayingSet(Song: TSong; const Mode: UTF8String);
var
  None: TNowPlayingSongs;
begin
  SetLength(None, 0);
  WriteSong(Song, Mode, '', None, 0);
end;

procedure NowPlayingSetJukebox(Song: TSong; const State: TNowPlayingJukebox);
var
  Extra: UTF8String;
begin
  Extra := ',"pause":' + BoolToStr(State.Paused, 'true', 'false') +
           ',"suivante":' + BoolToStr(State.HasNext, 'true', 'false') +
           ',"voix":' + BoolToStr(State.HasVocals, 'true', 'false') +
           ',"volume_voix":' + IntToStr(State.VocalsVolume);
  WriteSong(Song, 'jukebox', Extra, State.Upcoming, State.Total);
end;

procedure NowPlayingClear;
begin
  LastJson := '';
  try
    if NowPlayingFile.IsFile then
      NowPlayingFile.DeleteFile;
  except
    on E: Exception do
      Log.LogWarn('Could not delete en-cours.json: ' + E.Message, 'NowPlayingClear');
  end;
end;

end.
