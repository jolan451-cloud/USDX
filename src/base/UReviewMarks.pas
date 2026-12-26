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

unit UReviewMarks;

{ Notes a passage of a song that has to be checked later (lyrics out of time,
  wrong words, ...), while the song is playing in the jukebox.

  The marks go to the folder "Signalements" in the game's user folder, in the
  same two files and the same format as the reports that the guests send from
  the evening page (outils\soiree\serveur_soiree.py):
  - "Signalements reçus.txt" : to read
  - "signalements.jsonl"     : one JSON object per line, for the tools. A mark
                               has three more members than a report: "temps"
                               (seconds), "fichier" and "lignes". }

interface

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

{$I switches.inc}

{$CODEPAGE UTF8} // the texts below have accents

uses
  USong;

{ Notes the passage of Song at Time (seconds, same clock as the lyrics).
  Passage: short description of the passage, to be shown on the screen.
  Returns false if the mark could not be saved. }
function MarkPassageForReview(Song: TSong; Time: real; out Passage: UTF8String): boolean;

implementation

uses
  Classes,
  SysUtils,
  Math,
  ULog,
  UMusic,
  UNote,
  UNowPlaying,
  UPath,
  UPlatform,
  UPlaylist;

const
  REPORT_FOLDER = 'Signalements';
  REPORT_TEXT_FILE: UTF8String = 'Signalements reçus.txt';
  REPORT_JSON_FILE: UTF8String = 'signalements.jsonl';
  REPORT_NAME: UTF8String = 'Jukebox';
  REPORT_PROBLEM: UTF8String = 'Passage à revoir';
  UTF8_BOM: UTF8String = #$FEFF;
  DASH: UTF8String = ' — ';
  QUOTE_OPEN: UTF8String = '« ';
  QUOTE_CLOSE: UTF8String = ' »';
  DETAILS_LABEL: UTF8String = '   - Détails : ';
  NEW_LINE = #10;

function FormatTime(Time: real): UTF8String;
var
  Seconds: integer;
begin
  Seconds := Max(0, Trunc(Time));
  Result := Format('%d:%.2d', [Seconds div 60, Seconds mod 60]);
end;

function LineText(const Line: TLine): UTF8String;
var
  I: integer;
begin
  Result := '';
  for I := 0 to High(Line.Notes) do
    Result := Result + Line.Notes[I].Text;
  Result := Trim(Result);
end;

function LineTime(const Line: TLine; Song: TSong): real;
begin
  Result := GetTimeFromBeat(Line.Notes[0].StartBeat, Song);
end;

{ Index of the last line that has started at Time, -1 before the first one }
function FindLine(const Track: TLines; Song: TSong; Time: real): integer;
var
  I: integer;
begin
  Result := -1;
  for I := 0 to High(Track.Lines) do
    if (Length(Track.Lines[I].Notes) > 0) and (LineTime(Track.Lines[I], Song) <= Time) then
      Result := I;
end;

{ Adds Content at the end of the file with a single write, because the evening
  page may add its reports to the same file. }
procedure AppendToFile(const FileName: IPath; const Content: UTF8String);
var
  Stream: TStream;
begin
  if FileName.IsFile then
    Stream := TBinaryFileStream.Create(FileName, fmOpenReadWrite or fmShareDenyNone)
  else
    Stream := TBinaryFileStream.Create(FileName, fmCreate);
  try
    Stream.Seek(0, soEnd);
    Stream.WriteBuffer(Content[1], Length(Content));
  finally
    Stream.Free;
  end;
end;

function MarkPassageForReview(Song: TSong; Time: real; out Passage: UTF8String): boolean;
var
  Folder, TextFile: IPath;
  Moment, Details, Source, Lines, Prefix, Quoted, Report, Json: UTF8String;
  Track, Current, I: integer;
  Now: TDateTime;
  PointFormat: TFormatSettings;
begin
  Result := false;
  Passage := FormatTime(Time);
  Moment := Passage;
  Details := '';
  Lines := '';

  // the line that is sung, and the one before it: the key is often pressed a
  // little too late
  for Track := 0 to High(Song.Tracks) do
  begin
    Prefix := '';
    if (Length(Song.Tracks) > 1) then
      Prefix := 'P' + IntToStr(Track + 1) + ' ';

    Current := FindLine(Song.Tracks[Track], Song, Time);
    for I := Max(0, Current - 1) to Current do
    begin
      if (Length(Song.Tracks[Track].Lines[I].Notes) = 0) then
        Continue;
      Quoted := QUOTE_OPEN + LineText(Song.Tracks[Track].Lines[I]) + QUOTE_CLOSE;

      if (I = Current) then
      begin
        Moment := Moment + ', ' + Prefix + Quoted;
        Passage := Passage + '  ' + Quoted;
      end
      else
      begin
        if (Details <> '') then
          Details := Details + ' ; ';
        Details := Details + Prefix + 'ligne juste avant : ' + Quoted +
          ' (' + FormatTime(LineTime(Song.Tracks[Track].Lines[I], Song)) + ')';
      end;

      if (Lines <> '') then
        Lines := Lines + ',';
      Lines := Lines + '{"chanteur":' + IntToStr(Track + 1) +
        ',"ligne":' + IntToStr(I + 1) +
        ',"debut_beat":' + IntToStr(Song.Tracks[Track].Lines[I].Notes[0].StartBeat) +
        ',"texte":' + JsonStr(LineText(Song.Tracks[Track].Lines[I])) + '}';
    end;
  end;

  Source := '';
  if Assigned(Song.Path) and Assigned(Song.FileName) then
    Source := Song.Path.Append(Song.FileName).ToUTF8;

  Now := SysUtils.Now;
  PointFormat := DefaultFormatSettings;
  PointFormat.DecimalSeparator := '.';

  Report := FormatDateTime('dd"/"mm hh"h"nn', Now) + DASH + REPORT_NAME + ' : ' +
    Song.Artist + DASH + SongListTitle(Song) + NEW_LINE +
    '   - ' + REPORT_PROBLEM + NEW_LINE +
    '   - Moment : ' + Moment + NEW_LINE;
  if (Details <> '') then
    Report := Report + DETAILS_LABEL + Details + NEW_LINE;
  Report := Report + NEW_LINE;

  Json := '{"date": ' + JsonStr(FormatDateTime('yyyy"-"mm"-"dd hh":"nn', Now)) +
    ', "nom": ' + JsonStr(REPORT_NAME) +
    ', "artiste": ' + JsonStr(Song.Artist) +
    ', "titre": ' + JsonStr(SongListTitle(Song)) +
    ', "problemes": [' + JsonStr(REPORT_PROBLEM) + ']' +
    ', "moment": ' + JsonStr(Moment) +
    ', "details": ' + JsonStr(Details) +
    ', "temps": ' + FormatFloat('0.00', Max(0, Time), PointFormat) +
    ', "fichier": ' + JsonStr(Source) +
    ', "lignes": [' + Lines + ']}' + NEW_LINE;

  try
    Folder := Platform.GetGameUserPath.Append(REPORT_FOLDER, pdAppend);
    if (not Folder.IsDirectory) and (not Folder.CreateDirectory(true)) then
      raise Exception.Create('could not create ' + Folder.ToUTF8);

    TextFile := Folder.Append(REPORT_TEXT_FILE);
    if (not TextFile.IsFile) then
      Report := UTF8_BOM + Report; // like the evening page
    AppendToFile(TextFile, Report);
    AppendToFile(Folder.Append(REPORT_JSON_FILE), Json);
    Result := true;
  except
    on E: Exception do
      Log.LogError('Could not save the passage to review: ' + E.Message, 'MarkPassageForReview');
  end;
end;

end.
