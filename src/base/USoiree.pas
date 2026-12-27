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

unit USoiree;

{ Link with the local web page of the karaoke evening (outils\soiree).

  The page drops small text files in the game's user folder:
  - "demandes\*.txt"  : a guest asks for a song (line 1 artist, line 2 title).
                        The jukebox adds it at the end of its list if it is
                        not there yet.
  - "reactions\*.txt" : a guest sends a reaction (applause, fire, ...).
                        It floats up the screen for a few seconds.
  - "commandes\*.txt" : the remote control page drives the jukebox:
                        "pause", "lecture" (play), "suivante" (next song),
                        "volume N" (vocals volume, N = 0..100),
                        "notes N" or "score N" (N = 1: show, 0: hide),
                        "chanteur1 N" or "chanteur2 N" (the same for the notes
                        and the score of one singer),
                        "score1 N" or "score2 N" (the score of one singer).
  Every file is deleted once read. }

interface

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

{$I switches.inc}

type
  TSongRequest = record
    Artist: UTF8String;
    Title:  UTF8String;
  end;
  TSongRequests = array of TSongRequest;

  TRemoteAction = (raPause, raPlay, raNext, raVocalsVolume, raNotes, raScore,
    raSinger1, raSinger2, raScore1, raScore2);
  TRemoteCommand = record
    Action: TRemoteAction;
    Value:  integer;        // raVocalsVolume: percent, others: 0 or 1
  end;
  TRemoteCommands = array of TRemoteCommand;

{ Reads and deletes the waiting song requests. }
function SoireeTakeRequests: TSongRequests;

{ Deletes the waiting song requests without using them. }
procedure SoireeDropRequests;

{ Reads and deletes the waiting remote control commands, oldest first
  (at most every 150 ms, otherwise the result is empty). }
function SoireeTakeCommands: TRemoteCommands;

{ Reads new reactions (at most every 300 ms) and draws the floating ones.
  Call it at the end of a screen's Draw. }
procedure SoireeDrawReactions;

{ Removes the reactions still on screen (when a screen is left). }
procedure SoireeClearReactions;

implementation

uses
  Classes,
  SysUtils,
  Math,
  sdl2,
  UGraphic,
  ULog,
  UPath,
  UPathUtils,
  UFilesystem,
  UPlatform,
  URenderer;

const
  REACTION_CODES: array[0..5] of string = ('bravo', 'feu', 'coeur', 'rire', 'mains', 'wow');
  REACTION_LIFE = 3800;   // ms on screen
  MAX_REACTIONS = 60;     // on screen at the same time

type
  TReaction = record
    Kind:  integer;
    Start: cardinal;
    X:     single;   // 0..1 of the screen width
    Sway:  single;
    Size:  single;
  end;

var
  Reactions: array of TReaction;
  ReactionTex: array[0..5] of TTexture;
  TexturesLoaded: boolean = false;
  LastPoll: cardinal = 0;
  LastCommandPoll: cardinal = 0;

function UserFolder(const Name: string): IPath;
begin
  Result := Platform.GetGameUserPath.Append(Name, pdAppend);
end;

function ReadSmallFile(const FileName: IPath): UTF8String;
var
  Stream: TStream;
  Size: integer;
begin
  Result := '';
  Stream := TBinaryFileStream.Create(FileName, fmOpenRead);
  try
    Size := Min(Stream.Size, 4096);
    SetLength(Result, Size);
    if Size > 0 then
      Stream.ReadBuffer(Result[1], Size);
  finally
    Stream.Free;
  end;
  // UTF-8 byte order mark
  if Copy(Result, 1, 3) = #$EF#$BB#$BF then
    Delete(Result, 1, 3);
end;

{ Returns the contents of the .txt files of a folder (oldest name first) and
  deletes them. Files still being written by the page end in .tmp and are
  left alone. }
function TakeFiles(const Folder: IPath): TStringList;
var
  Iter: IFileIterator;
  Info: TFileInfo;
  Names: TStringList;
  I: integer;
  FileName: IPath;
begin
  Result := TStringList.Create;
  if not Folder.IsDirectory then
    Exit;
  Names := TStringList.Create;
  try
    Iter := FileSystem.FileFind(Folder.Append('*.txt'), 0);
    while Iter.HasNext do
    begin
      Info := Iter.Next;
      Names.Add(Info.Name.ToUTF8);
    end;
    Names.Sort;
    for I := 0 to Names.Count - 1 do
    begin
      FileName := Folder.Append(Path(Names[I]));
      try
        Result.Add(ReadSmallFile(FileName));
      except
        on E: Exception do
          Log.LogWarn('Could not read ' + FileName.ToUTF8 + ': ' + E.Message, 'USoiree');
      end;
      FileName.DeleteFile;
    end;
  finally
    Names.Free;
  end;
end;

function SoireeTakeRequests: TSongRequests;
var
  Files: TStringList;
  Lines: TStringList;
  I: integer;
begin
  SetLength(Result, 0);
  try
    Files := TakeFiles(UserFolder('demandes'));
    Lines := TStringList.Create;
    try
      for I := 0 to Files.Count - 1 do
      begin
        Lines.Text := Files[I];
        if (Lines.Count >= 2) and (Trim(Lines[1]) <> '') then
        begin
          SetLength(Result, Length(Result) + 1);
          Result[High(Result)].Artist := Trim(Lines[0]);
          Result[High(Result)].Title := Trim(Lines[1]);
        end;
      end;
    finally
      Lines.Free;
      Files.Free;
    end;
  except
    on E: Exception do
      Log.LogWarn('Could not read the song requests: ' + E.Message, 'SoireeTakeRequests');
  end;
end;

procedure SoireeDropRequests;
begin
  try
    TakeFiles(UserFolder('demandes')).Free;
  except
  end;
end;

function SoireeTakeCommands: TRemoteCommands;
const
  VOLUME_PREFIX = 'volume ';
var
  Files: TStringList;
  I, Volume: integer;
  Code: string;

  procedure Add(Action: TRemoteAction; Value: integer);
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)].Action := Action;
    Result[High(Result)].Value := Value;
  end;

begin
  SetLength(Result, 0);
  if (SDL_GetTicks() - LastCommandPoll < 150) then
    Exit;
  LastCommandPoll := SDL_GetTicks();
  try
    Files := TakeFiles(UserFolder('commandes'));
    try
      for I := 0 to Files.Count - 1 do
      begin
        Code := LowerCase(Trim(Files[I]));
        if (Code = 'pause') then
          Add(raPause, 0)
        else if (Code = 'lecture') then
          Add(raPlay, 0)
        else if (Code = 'suivante') then
          Add(raNext, 0)
        else if (Copy(Code, 1, Length(VOLUME_PREFIX)) = VOLUME_PREFIX) and
                TryStrToInt(Copy(Code, Length(VOLUME_PREFIX) + 1, MaxInt), Volume) then
          Add(raVocalsVolume, EnsureRange(Volume, 0, 100))
        else if (Code = 'notes 0') or (Code = 'notes 1') then
          Add(raNotes, Ord(Code = 'notes 1'))
        else if (Code = 'score 0') or (Code = 'score 1') then
          Add(raScore, Ord(Code = 'score 1'))
        else if (Code = 'chanteur1 0') or (Code = 'chanteur1 1') then
          Add(raSinger1, Ord(Code = 'chanteur1 1'))
        else if (Code = 'chanteur2 0') or (Code = 'chanteur2 1') then
          Add(raSinger2, Ord(Code = 'chanteur2 1'))
        else if (Code = 'score1 0') or (Code = 'score1 1') then
          Add(raScore1, Ord(Code = 'score1 1'))
        else if (Code = 'score2 0') or (Code = 'score2 1') then
          Add(raScore2, Ord(Code = 'score2 1'));
      end;
    finally
      Files.Free;
    end;
  except
    on E: Exception do
      Log.LogWarn('Could not read the remote control commands: ' + E.Message, 'SoireeTakeCommands');
  end;
end;

procedure LoadTextures;
var
  I: integer;
  FileName: IPath;
begin
  TexturesLoaded := true;
  for I := 0 to High(REACTION_CODES) do
  begin
    ReactionTex[I] := nil;
    FileName := ResourcesPath.Append('reactions', pdAppend).Append(REACTION_CODES[I] + '.png');
    if FileName.IsFile then
      ReactionTex[I] := Renderer.LoadTexture(FileName, TEXTURE_TYPE_TRANSPARENT, 0);
    if ReactionTex[I] = nil then
      Log.LogWarn('Missing reaction image ' + FileName.ToUTF8, 'USoiree');
  end;
end;

procedure AddReaction(Kind: integer);
var
  Now: cardinal;
begin
  if Length(Reactions) >= MAX_REACTIONS then
    Exit;
  Now := SDL_GetTicks();
  SetLength(Reactions, Length(Reactions) + 1);
  with Reactions[High(Reactions)] do
  begin
    // short random delay so that a burst does not leave as one block
    Start := Now + cardinal(Random(600));
    X := 0.06 + Random * 0.88;
    Sway := 0.5 + Random * 1.5;
    Size := 0.85 + Random * 0.35;
  end;
  Reactions[High(Reactions)].Kind := Kind;
end;

procedure PollReactions;
var
  Files: TStringList;
  I, K: integer;
  Code: string;
begin
  try
    Files := TakeFiles(UserFolder('reactions'));
    try
      for I := 0 to Files.Count - 1 do
      begin
        Code := LowerCase(Trim(Files[I]));
        for K := 0 to High(REACTION_CODES) do
          if Code = REACTION_CODES[K] then
            AddReaction(K);
      end;
    finally
      Files.Free;
    end;
  except
    on E: Exception do
      Log.LogWarn('Could not read the reactions: ' + E.Message, 'PollReactions');
  end;
end;

procedure SoireeDrawReactions;
var
  Now: cardinal;
  I, Kept: integer;
  Age, Progress, Alpha, S, Base: single;
  Tex: TTexture;
begin
  Now := SDL_GetTicks();
  if (Now - LastPoll > 300) then
  begin
    LastPoll := Now;
    PollReactions;
  end;
  if Length(Reactions) = 0 then
    Exit;
  if not TexturesLoaded then
    LoadTextures;

  Base := RenderH / 8;
  Kept := 0;
  for I := 0 to High(Reactions) do
  begin
    if integer(Now - Reactions[I].Start) < 0 then
    begin
      // not started yet
      Reactions[Kept] := Reactions[I];
      Inc(Kept);
      Continue;
    end;
    Age := Now - Reactions[I].Start;
    if Age > REACTION_LIFE then
      Continue;
    Reactions[Kept] := Reactions[I];
    Inc(Kept);

    Tex := ReactionTex[Reactions[I].Kind];
    if Tex = nil then
      Continue;
    Progress := Age / REACTION_LIFE;
    // pop in, then fade out during the last third
    if Progress < 0.08 then
      S := Progress / 0.08
    else
      S := 1;
    if Progress > 0.66 then
      Alpha := (1 - Progress) / 0.34
    else
      Alpha := 1;
    S := S * Base * Reactions[I].Size;

    Tex.W := S;
    Tex.H := S;
    Tex.X := Reactions[I].X * RenderW + Sin(Progress * 6.28 * Reactions[I].Sway) * RenderW * 0.025 - S / 2;
    Tex.Y := RenderH - Progress * RenderH * 0.75 - S;
    Tex.Z := 0.9;
    Tex.Alpha := Alpha;
    Tex.ColR := 1;
    Tex.ColG := 1;
    Tex.ColB := 1;
    Tex.Int := 1;
    Renderer.DrawTexture(Tex);
  end;
  SetLength(Reactions, Kept);
end;

procedure SoireeClearReactions;
begin
  SetLength(Reactions, 0);
end;

end.
