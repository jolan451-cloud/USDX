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

unit UJukeboxFilter;

{
  Filters of the jukebox song list: decade, language and duets only.
}

interface

{$MODE OBJFPC}{$H+}

{$I switches.inc}

uses
  USong;

const
  ANY_DECADE     = -1;
  UNKNOWN_DECADE = 0; // songs without #YEAR

type
  TLanguageKeys = array of UTF8String;
  TSongIDs = array of integer;

  TJukeboxFilter = record
    Decade:    integer;    // ANY_DECADE, UNKNOWN_DECADE or the first year: 1980
    Language:  UTF8String; // key made by SongLanguageKeys, '' for any
    DuetsOnly: boolean;
  end;

const
  NO_JUKEBOX_FILTER: TJukeboxFilter = (Decade: ANY_DECADE; Language: ''; DuetsOnly: false);

{ Splits the value of #LANGUAGE into keys that do not depend on the spelling:
  "French, English" gives french and english, "Español" gives spanish and
  "Portuguese (Brazil)" gives portuguese. Never empty. }
function SongLanguageKeys(const Value: UTF8String): TLanguageKeys;

function SongDecade(Year: integer): integer;

function FilterIsActive(const Filter: TJukeboxFilter): boolean;
function FilterMatches(const Filter: TJukeboxFilter; Song: TSong): boolean;

{ Changes the decade (oldest first, unknown last) or the language (the one with
  the most songs first) to the next or previous one. "Any" is part of the round.
  Only values that find songs together with the other filters are offered.
  Songs: indexes in CatSongs.Song }
procedure FilterStepDecade(var Filter: TJukeboxFilter; const Songs: array of integer; Forwards: boolean);
procedure FilterStepLanguage(var Filter: TJukeboxFilter; const Songs: array of integer; Forwards: boolean);
{ Duets only on/off. Stays off if no duet matches the other filters. }
procedure FilterToggleDuets(var Filter: TJukeboxFilter; const Songs: array of integer);

// texts for the buttons
function FilterDecadeCaption(const Filter: TJukeboxFilter): UTF8String;
function FilterLanguageCaption(const Filter: TJukeboxFilter): UTF8String;

implementation

uses
  SysUtils,
  ULanguage,
  USongs,
  UUnicodeUtils;

const
  // other spellings of a language, without accents and in lower case
  LANGUAGE_ALIASES: array[0..12, 0..1] of string = (
    ('francais',   'french'),
    ('anglais',    'english'),
    ('espanol',    'spanish'),
    ('espagnol',   'spanish'),
    ('castellano', 'spanish'),
    ('deutsch',    'german'),
    ('allemand',   'german'),
    ('italiano',   'italian'),
    ('italien',    'italian'),
    ('portugues',  'portuguese'),
    ('portugais',  'portuguese'),
    ('inconnu',    'unknown'),
    ('inconnue',   'unknown'));

function SongLanguageKeys(const Value: UTF8String): TLanguageKeys;
var
  Rest, Key: UTF8String;
  I, P: integer;
  Known: boolean;
begin
  Result := nil;
  Rest := LowerCase(TransliterateToASCII(Value));

  // remove remarks such as "(romanized)"
  P := Pos('(', Rest);
  while (P > 0) do
  begin
    I := P;
    while (I < Length(Rest)) and (Rest[I] <> ')') do
      Inc(I);
    Delete(Rest, P, I - P + 1);
    P := Pos('(', Rest);
  end;

  Rest := StringReplace(StringReplace(Rest, ';', ',', [rfReplaceAll]), '/', ',', [rfReplaceAll]) + ',';
  while (Rest <> '') do
  begin
    P := Pos(',', Rest);
    Key := Trim(Copy(Rest, 1, P - 1));
    Delete(Rest, 1, P);
    if (Key = '') then
      Continue;

    for I := 0 to High(LANGUAGE_ALIASES) do
      if (Key = LANGUAGE_ALIASES[I, 0]) then
        Key := LANGUAGE_ALIASES[I, 1];

    Known := false;
    for I := 0 to High(Result) do
      Known := Known or (Result[I] = Key);
    if (not Known) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Key;
    end;
  end;

  if (Length(Result) = 0) then
  begin
    SetLength(Result, 1);
    Result[0] := 'unknown';
  end;
end;

function SongDecade(Year: integer): integer;
begin
  if (Year <= 0) then
    Result := UNKNOWN_DECADE
  else
    Result := (Year div 10) * 10;
end;

function FilterIsActive(const Filter: TJukeboxFilter): boolean;
begin
  Result := (Filter.Decade <> ANY_DECADE) or (Filter.Language <> '') or Filter.DuetsOnly;
end;

function FilterMatches(const Filter: TJukeboxFilter; Song: TSong): boolean;
var
  Keys: TLanguageKeys;
  I: integer;
begin
  Result := false;
  if (Filter.DuetsOnly) and (not Song.isDuet) then
    Exit;
  if (Filter.Decade <> ANY_DECADE) and (SongDecade(Song.Year) <> Filter.Decade) then
    Exit;
  if (Filter.Language <> '') then
  begin
    Keys := SongLanguageKeys(Song.Language);
    for I := 0 to High(Keys) do
      if (Keys[I] = Filter.Language) then
        Exit(true);
    Exit;
  end;
  Result := true;
end;

procedure FilterStepDecade(var Filter: TJukeboxFilter; const Songs: array of integer; Forwards: boolean);
var
  Others: TJukeboxFilter;
  I, Decade, Current, Best: integer;

  // place in the round: any, 1940, 1950, ..., unknown
  function Place(Value: integer): integer;
  begin
    if (Value = UNKNOWN_DECADE) then
      Result := MaxInt
    else
      Result := Value;
  end;

begin
  Others := Filter;
  Others.Decade := ANY_DECADE;
  Current := Filter.Decade;

  // the closest decade after (or before) the current one, else "any". Before
  // "any" comes the last one.
  Best := ANY_DECADE;
  for I := 0 to High(Songs) do
  begin
    if (not FilterMatches(Others, CatSongs.Song[Songs[I]])) then
      Continue;
    Decade := SongDecade(CatSongs.Song[Songs[I]].Year);
    if (Forwards) then
    begin
      if (Place(Decade) > Place(Current)) and
         ((Best = ANY_DECADE) or (Place(Decade) < Place(Best))) then
        Best := Decade;
    end
    else if ((Current = ANY_DECADE) or (Place(Decade) < Place(Current))) and
            ((Best = ANY_DECADE) or (Place(Decade) > Place(Best))) then
      Best := Decade;
  end;
  Filter.Decade := Best;
end;

procedure FilterStepLanguage(var Filter: TJukeboxFilter; const Songs: array of integer; Forwards: boolean);
var
  Others: TJukeboxFilter;
  Languages, Keys: TLanguageKeys;
  Counts: TSongIDs;
  I, J, K, Count: integer;
  Key: UTF8String;
begin
  Others := Filter;
  Others.Language := '';

  // number of songs of each language
  Languages := nil;
  Counts := nil;
  for I := 0 to High(Songs) do
  begin
    if (not FilterMatches(Others, CatSongs.Song[Songs[I]])) then
      Continue;
    Keys := SongLanguageKeys(CatSongs.Song[Songs[I]].Language);
    for K := 0 to High(Keys) do
    begin
      J := 0;
      while (J <= High(Languages)) and (Languages[J] <> Keys[K]) do
        Inc(J);
      if (J > High(Languages)) then
      begin
        SetLength(Languages, J + 1);
        SetLength(Counts, J + 1);
        Languages[J] := Keys[K];
        Counts[J] := 0;
      end;
      Inc(Counts[J]);
    end;
  end;

  // most songs first, then by name
  for I := 1 to High(Languages) do
  begin
    Key := Languages[I];
    Count := Counts[I];
    J := I;
    while (J > 0) and ((Counts[J - 1] < Count) or
          ((Counts[J - 1] = Count) and (Languages[J - 1] > Key))) do
    begin
      Languages[J] := Languages[J - 1];
      Counts[J] := Counts[J - 1];
      Dec(J);
    end;
    Languages[J] := Key;
    Counts[J] := Count;
  end;

  // -1 is "any"
  J := High(Languages);
  while (J >= 0) and (Languages[J] <> Filter.Language) do
    Dec(J);
  if (Forwards) then
    Inc(J)
  else if (J = -1) then
    J := High(Languages)
  else
    Dec(J);

  if (J < 0) or (J > High(Languages)) then
    Filter.Language := ''
  else
    Filter.Language := Languages[J];
end;

procedure FilterToggleDuets(var Filter: TJukeboxFilter; const Songs: array of integer);
var
  I: integer;
begin
  Filter.DuetsOnly := not Filter.DuetsOnly;
  if (not Filter.DuetsOnly) then
    Exit;

  for I := 0 to High(Songs) do
    if (FilterMatches(Filter, CatSongs.Song[Songs[I]])) then
      Exit;
  Filter.DuetsOnly := false;
end;

function FilterDecadeCaption(const Filter: TJukeboxFilter): UTF8String;
begin
  case Filter.Decade of
    ANY_DECADE:     Result := Language.Translate('OPTION_VALUE_DECADE');
    UNKNOWN_DECADE: Result := Language.Translate('JUKEBOX_FILTER_NO_YEAR');
    else            Result := Format(Language.Translate('JUKEBOX_FILTER_DECADE'), [Filter.Decade]);
  end;
end;

function FilterLanguageCaption(const Filter: TJukeboxFilter): UTF8String;
var
  ID: UTF8String;
begin
  if (Filter.Language = '') then
    Exit(Language.Translate('OPTION_VALUE_LANGUAGE'));

  ID := 'JUKEBOX_LANGUAGE_' + UpperCase(Filter.Language);
  Result := Language.Translate(ID);
  // no translation: the English name, as in the song files
  if (Result = ID) then
    Result := UpperCase(Copy(Filter.Language, 1, 1)) + Copy(Filter.Language, 2, Length(Filter.Language));
end;

end.
