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

unit UEveningHistory;

{ Songs already played during the evening (jukebox and sing screen) and the
  smart shuffle of the jukebox.

  The history is kept in "soiree-historique.txt" in the game's user folder, so
  that it survives a restart of the game. Songs are forgotten after
  EVENING_HOURS hours.

  All artists and titles given to this unit are expected in the lower case
  ASCII form (TSong.ArtistASCII, TSong.TitleASCII). }

interface

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

{$I switches.inc}

type
  TIntegerArray = array of integer;
  TShuffleSong = record
    ID:     integer;    // index in CatSongs
    Artist: UTF8String;
    Played: boolean;    // already played this evening
  end;
  TShuffleSongs = array of TShuffleSong;

procedure EveningMarkPlayed(const Artist, Title: UTF8String);
function  EveningIsPlayed(const Artist, Title: UTF8String): boolean;
procedure EveningForget(const Artist, Title: UTF8String);

{ True if both songs have an artist in common, e.g.
  "Calvin Harris & Dua Lipa" and "Dua Lipa feat. Angele" }
function SameArtist(const ArtistA, ArtistB: UTF8String): boolean;

{ Random order of Songs: songs not played yet first, and no two songs of the
  same artist in a row as far as possible. PrevArtist is the artist of the song
  before the first one ('' if there is none). }
function SmartShuffle(const Songs: TShuffleSongs; const PrevArtist: UTF8String): TIntegerArray;

implementation

uses
  Classes,
  SysUtils,
  UPath,
  UPlatform,
  ULog;

const
  EVENING_HOURS = 12;
  HISTORY_FILE  = 'soiree-historique.txt';

type
  TNames = array of UTF8String;

  THistoryEntry = record
    Time:   TDateTime;
    Artist: UTF8String;
    Title:  UTF8String; // without duet marker
  end;

var
  History: array of THistoryEntry;
  HistoryLoaded: boolean = false;
  FileFormat: TFormatSettings;

{ artists and titles }

// keeps letters and digits only: "boney m." = "boney m"
function Simplify(const S: UTF8String): UTF8String;
var
  I: integer;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
    if (S[I] in ['a'..'z', '0'..'9', #128..#255]) then
      Result := Result + S[I]
    else if (S[I] = ' ') and (Result <> '') and (Result[Length(Result)] <> ' ') then
      Result := Result + ' ';
  end;
  Result := Trim(Result);
  if (Copy(Result, 1, 4) = 'the ') then
    Delete(Result, 1, 4);
end;

// "david guetta feat. sia & fetty wap" -> david guetta, sia, fetty wap
function SplitArtists(const Artist: UTF8String): TNames;
const
  SEPARATORS: array[0..19] of UTF8String = (
    ' feat. ', ' feat ', ' ft. ', ' ft ', ' featuring ', ' avec ', ' with ',
    ' vs. ', ' vs ', ' and ', ' et ', ' y ', ' x ',
    '&', '+', ',', ';', '/', '(', ')');
var
  Rest, Name: UTF8String;
  I, P: integer;
begin
  SetLength(Result, 0);
  Rest := ' ' + LowerCase(Artist) + ' ';
  for I := 0 to High(SEPARATORS) do
    Rest := StringReplace(Rest, SEPARATORS[I], ' | ', [rfReplaceAll]);
  Rest := Rest + '|';

  P := Pos('|', Rest);
  while (P > 0) do
  begin
    Name := Simplify(Copy(Rest, 1, P - 1));
    Delete(Rest, 1, P);
    if (Name <> '') then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Name;
    end;
    P := Pos('|', Rest);
  end;

  // nothing usable (e.g. only symbols): take the artist as it is
  if (Length(Result) = 0) and (Trim(Artist) <> '') then
  begin
    SetLength(Result, 1);
    Result[0] := Trim(Artist);
  end;
end;

function HaveCommonName(const A, B: TNames): boolean;
var
  I, J: integer;
begin
  Result := true;
  for I := 0 to High(A) do
    for J := 0 to High(B) do
      if (A[I] = B[J]) then
        Exit;
  Result := false;
end;

function SameArtist(const ArtistA, ArtistB: UTF8String): boolean;
begin
  Result := HaveCommonName(SplitArtists(ArtistA), SplitArtists(ArtistB));
end;

// the duet version of a song is the same song: remove "- DUO", "[DUET]", ...
function BaseTitle(const Title: UTF8String): UTF8String;
const
  MARKERS: array[0..5] of UTF8String =
    ('[duet]', '(duet)', '[duo]', '(duo)', '[multi]', '- duo');
var
  I: integer;
  Found: boolean;
begin
  Result := Trim(LowerCase(Title));
  repeat
    Found := false;
    for I := 0 to High(MARKERS) do
      if (Length(Result) > Length(MARKERS[I])) and
         (Copy(Result, Length(Result) - Length(MARKERS[I]) + 1, MaxInt) = MARKERS[I]) then
      begin
        Result := Trim(Copy(Result, 1, Length(Result) - Length(MARKERS[I])));
        Found := true;
      end;
  until not Found;
end;

{ history }

function HistoryFile: IPath;
begin
  Result := Platform.GetGameUserPath.Append(HISTORY_FILE);
end;

function IsThisEvening(Time: TDateTime): boolean;
begin
  Result := Abs(Now - Time) < EVENING_HOURS / 24;
end;

procedure LoadHistory;
var
  Stream: TMemTextFileStream;
  Line: UTF8String;
  Fields: TStringList;
  Entry: THistoryEntry;
begin
  if HistoryLoaded then
    Exit;
  HistoryLoaded := true;
  SetLength(History, 0);
  try
    if not HistoryFile.IsFile then
      Exit;
    Fields := TStringList.Create;
    Stream := nil;
    try
      Fields.StrictDelimiter := true;
      Fields.Delimiter := #9;
      Fields.QuoteChar := #0;
      Stream := TMemTextFileStream.Create(HistoryFile, fmOpenRead or fmShareDenyNone);
      while Stream.ReadLine(Line) do
      begin
        Fields.DelimitedText := Line;
        if (Fields.Count = 3) and
           TryStrToDateTime(Fields[0], Entry.Time, FileFormat) and
           IsThisEvening(Entry.Time) then
        begin
          Entry.Artist := Fields[1];
          Entry.Title := Fields[2];
          SetLength(History, Length(History) + 1);
          History[High(History)] := Entry;
        end;
      end;
    finally
      Stream.Free;
      Fields.Free;
    end;
  except
    on E: Exception do
      Log.LogWarn('Could not read ' + HISTORY_FILE + ': ' + E.Message, 'UEveningHistory');
  end;
end;

procedure SaveHistory;
var
  Stream: TMemTextFileStream;
  I: integer;
begin
  try
    Stream := TMemTextFileStream.Create(HistoryFile, fmCreate);
    try
      for I := 0 to High(History) do
        Stream.WriteLine(DateTimeToStr(History[I].Time, FileFormat) + #9 +
          History[I].Artist + #9 + History[I].Title);
    finally
      Stream.Free;
    end;
  except
    on E: Exception do
      Log.LogWarn('Could not write ' + HISTORY_FILE + ': ' + E.Message, 'UEveningHistory');
  end;
end;

function FindPlayed(const Artist, Title: UTF8String): integer;
var
  I: integer;
  Base: UTF8String;
begin
  LoadHistory;
  Base := BaseTitle(Title);
  for I := High(History) downto 0 do
    if (History[I].Title = Base) and IsThisEvening(History[I].Time) and
       SameArtist(History[I].Artist, Artist) then
    begin
      Result := I;
      Exit;
    end;
  Result := -1;
end;

function EveningIsPlayed(const Artist, Title: UTF8String): boolean;
begin
  Result := (FindPlayed(Artist, Title) >= 0);
end;

procedure EveningMarkPlayed(const Artist, Title: UTF8String);
var
  I, Count: integer;
begin
  if (Title = '') or EveningIsPlayed(Artist, Title) then
    Exit;

  // drop the songs of an earlier evening
  Count := 0;
  for I := 0 to High(History) do
    if IsThisEvening(History[I].Time) then
    begin
      History[Count] := History[I];
      Inc(Count);
    end;

  SetLength(History, Count + 1);
  History[Count].Time := Now;
  History[Count].Artist := Trim(StringReplace(Artist, #9, ' ', [rfReplaceAll]));
  History[Count].Title := BaseTitle(StringReplace(Title, #9, ' ', [rfReplaceAll]));
  SaveHistory;
end;

procedure EveningForget(const Artist, Title: UTF8String);
var
  Index, I: integer;
begin
  Index := FindPlayed(Artist, Title);
  if (Index < 0) then
    Exit;
  for I := Index to High(History) - 1 do
    History[I] := History[I + 1];
  SetLength(History, Length(History) - 1);
  SaveHistory;
end;

{ shuffle }

function SmartShuffle(const Songs: TShuffleSongs; const PrevArtist: UTF8String): TIntegerArray;
var
  Names: array of TNames;       // artists of each song
  Keys:  array of TIntegerArray; // same as indexes in Artists
  Left:  TIntegerArray;         // songs to place per artist
  Artists: TStringList;
  Pool: TIntegerArray;
  Last: TNames;
  I, J, K, Tmp, Best, Placed: integer;
  Pass: boolean;

  // number of songs still to place of the most frequent artist of the song
  function Weight(Song: integer): integer;
  var
    N: integer;
  begin
    Result := 0;
    for N := 0 to High(Keys[Song]) do
      if (Left[Keys[Song][N]] > Result) then
        Result := Left[Keys[Song][N]];
  end;

begin
  SetLength(Result, Length(Songs));
  SetLength(Names, Length(Songs));
  SetLength(Keys, Length(Songs));
  Placed := 0;
  Last := SplitArtists(PrevArtist);

  Artists := TStringList.Create;
  try
    Artists.Sorted := true;
    Artists.Duplicates := dupIgnore;
    for I := 0 to High(Songs) do
    begin
      Names[I] := SplitArtists(Songs[I].Artist);
      for J := 0 to High(Names[I]) do
        Artists.Add(Names[I][J]);
    end;
    for I := 0 to High(Songs) do
    begin
      SetLength(Keys[I], Length(Names[I]));
      for J := 0 to High(Names[I]) do
        Keys[I][J] := Artists.IndexOf(Names[I][J]);
    end;
    SetLength(Left, Artists.Count);
  finally
    Artists.Free;
  end;

  // first the songs not played yet, then the others
  for Pass := false to true do
  begin
    SetLength(Pool, 0);
    for I := 0 to High(Left) do
      Left[I] := 0;
    for I := 0 to High(Songs) do
      if (Songs[I].Played = Pass) then
      begin
        SetLength(Pool, Length(Pool) + 1);
        Pool[High(Pool)] := I;
        for J := 0 to High(Keys[I]) do
          Inc(Left[Keys[I][J]]);
      end;

    // plain shuffle
    for I := High(Pool) downto 1 do
    begin
      J := Random(I + 1);
      Tmp := Pool[I];
      Pool[I] := Pool[J];
      Pool[J] := Tmp;
    end;

    // take the first song of another artist than the last one. An artist with
    // more than half of the remaining songs goes first, otherwise only songs
    // of this artist would be left at the end.
    while (Length(Pool) > 0) do
    begin
      Best := -1;
      for I := 0 to High(Pool) do
        if not HaveCommonName(Names[Pool[I]], Last) then
        begin
          if (Best < 0) then
            Best := I;
          if (Weight(Pool[I]) * 2 > Length(Pool)) then
          begin
            Best := I;
            Break;
          end;
        end;
      if (Best < 0) then
        Best := 0; // only songs of the same artist left

      K := Pool[Best];
      for I := Best to High(Pool) - 1 do
        Pool[I] := Pool[I + 1];
      SetLength(Pool, Length(Pool) - 1);
      for J := 0 to High(Keys[K]) do
        Dec(Left[Keys[K][J]]);

      Result[Placed] := Songs[K].ID;
      Inc(Placed);
      Last := Names[K];
    end;
  end;
end;

initialization
  Randomize;
  FileFormat := DefaultFormatSettings;
  FileFormat.DateSeparator := '-';
  FileFormat.TimeSeparator := ':';
  FileFormat.ShortDateFormat := 'yyyy-mm-dd';
  FileFormat.LongTimeFormat := 'hh:nn:ss';

end.
