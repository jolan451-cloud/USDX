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
    Notes:        boolean;          // the notes are shown
    Score:        boolean;          // the score is shown
    SingerOn:     array[0..1] of boolean;    // notes and score of this singer
    ScoreOn:      array[0..1] of boolean;    // score of this singer
    SingerColor:  array[0..1] of UTF8String; // name of the color
    Position:     real;             // position in the song in seconds
    Running:      boolean;          // the position moves on
  end;

{ NowPlayingSet is used by the sing screen, NowPlayingSetJukebox by the jukebox.
  The file is only rewritten when its content changes, so this can be
  called often. The position is the one at the time the file was written: while
  the song runs ("defile"), readers add the age of the file. }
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
  sdl2,
  UPath,
  UPlatform,
  UPlaylist,
  ULog;

var
  LastJson: UTF8String = ''; // without the position
  LastPosition:     real;
  LastPositionTick: cardinal;
  LastRunning:      boolean;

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

{ Extra: more JSON members, each one starting with a comma
  Position: the same, but a change of it alone does not rewrite the file
  Force: rewrite the file even if nothing else has changed
  Returns true if the file was written. }
function WriteSong(Song: TSong; const Mode, Extra, Position: UTF8String; Force: boolean; const Upcoming: TNowPlayingSongs; Total: integer): boolean;
var
  Json, Output, List: UTF8String;
  Stream: TStream;
  Folder, FileName: UTF8String;
  I: integer;
begin
  Result := false;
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
            ',"a_suivre":[' + List + ']';
    if (Json = LastJson) and (not Force) and NowPlayingFile.IsFile then
      Exit;
    Output := Json + Position + '}';
    Stream := TBinaryFileStream.Create(NowPlayingFile, fmCreate);
    try
      Stream.WriteBuffer(Output[1], Length(Output));
    finally
      Stream.Free;
    end;
    LastJson := Json;
    Result := true;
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
  WriteSong(Song, Mode, '', '', false, None, 0);
end;

procedure NowPlayingSetJukebox(Song: TSong; const State: TNowPlayingJukebox);
const
  MAX_DEVIATION = 0.5; // sec
var
  Extra, Position: UTF8String;
  Expected: real;
  Tick: cardinal;
  Moved: boolean;
  I: integer;
begin
  // what readers of the file calculate at the moment
  Tick := SDL_GetTicks();
  Expected := LastPosition;
  if (LastRunning) then
    Expected := Expected + (Tick - LastPositionTick) / 1000;
  Moved := (State.Running <> LastRunning) or (Abs(State.Position - Expected) > MAX_DEVIATION);

  Extra := ',"pause":' + BoolToStr(State.Paused, 'true', 'false') +
           ',"suivante":' + BoolToStr(State.HasNext, 'true', 'false') +
           ',"voix":' + BoolToStr(State.HasVocals, 'true', 'false') +
           ',"volume_voix":' + IntToStr(State.VocalsVolume) +
           ',"notes":' + BoolToStr(State.Notes, 'true', 'false') +
           ',"score":' + BoolToStr(State.Score, 'true', 'false');
  for I := 0 to High(State.SingerOn) do
    Extra := Extra + ',"chanteur' + IntToStr(I + 1) + '":' + BoolToStr(State.SingerOn[I], 'true', 'false') +
             ',"score' + IntToStr(I + 1) + '":' + BoolToStr(State.ScoreOn[I], 'true', 'false') +
             ',"couleur' + IntToStr(I + 1) + '":' + JsonStr(State.SingerColor[I]);
  Position := ',"position_ms":' + IntToStr(Round(State.Position * 1000)) +
              ',"defile":' + BoolToStr(State.Running, 'true', 'false');
  if WriteSong(Song, 'jukebox', Extra, Position, Moved, State.Upcoming, State.Total) then
  begin
    LastPosition := State.Position;
    LastPositionTick := Tick;
    LastRunning := State.Running;
  end;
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
