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

unit UJukeboxSinging;

{ Notes and score of two singers in the jukebox. Both are options that do not
  depend on each other (Ini.JukeboxNotes, Ini.JukeboxScore). The microphones are
  only used while at least one of them is on. }

interface

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

{$I switches.inc}

uses
  ULyrics;

const
  JUKEBOX_SINGERS = 2;

  // msec until the summary shows the final score
  JUKEBOX_RESULT_GROW_TIME = 1500;

type
  TJukeboxSinging = class
    private
      fOpen:         boolean; // the jukebox is on screen
      fCapturing:    boolean; // the microphones are in use
      fDuet:         boolean; // each singer has its own part
      fSongReady:    boolean;
      fScoredBeat:   integer; // last beat that counted for the score
      // singers hidden by the user (not saved): now, and the last choice in a
      // song that is no duet
      fHidden, fHiddenSolo: array[0..JUKEBOX_SINGERS-1] of boolean;
      // the same for the score alone, the notes stay
      fScoreHidden, fScoreHiddenSolo: array[0..JUKEBOX_SINGERS-1] of boolean;
      fScoreOption: integer; // Ini.JukeboxScore at the last change
      fHasMic:       array[0..JUKEBOX_SINGERS-1] of boolean;
      fEmptyLines:   array[0..JUKEBOX_SINGERS-1] of integer; // lines without points
      fOldPlayersPlay: integer;
      fRowTop, fRowHeight: array[0..JUKEBOX_SINGERS-1] of real; // last layout
      fNotesRight:   real; // right end of the notes in the last frame
      fNotesShown:   array[0..JUKEBOX_SINGERS-1] of boolean; // in the last frame
      fMessage:      UTF8String;
      fMessageTick:  cardinal;

      function TrackOf(Singer: integer): integer;
      function IsSingerShown(Singer: integer): boolean;
      procedure ClearNotes(Track: integer);
      procedure ResetScores;
      procedure SentenceEnd(Track, LineIndex: integer);
      function DrawNotes(Singer: integer; Right: real): boolean;
      procedure DrawScore(Singer: integer);
      function IsInResult(Singer: integer): boolean;
      procedure DrawSingerResult(Singer: integer; CenterX, Progress: real);
    public
      procedure Open;
      procedure Close;

      // true if the notes or the score are shown
      function IsActive: boolean;
      // starts or stops the microphones after a change of the options
      procedure UpdateCapture;

      procedure SongUnloaded; // CurrentSong changes
      procedure SongLoaded(Duet: boolean);
      // to be called after a jump in the song, with the new lyrics time set
      procedure PositionChanged;
      procedure SentenceChanged(Track: integer);
      procedure Detect;

      procedure Draw(Lyrics, LyricsDuet: TLyricEngine);
      procedure ShowMessage(const Text: UTF8String);
      procedure DrawMessage;

      function HasMicrophone: boolean;

      // Notes and score of one singer. At least one singer always stays on:
      // hiding the last one shows the other one. A duet starts with both, the
      // other songs with the last choice.
      function IsSingerOn(Singer: integer): boolean;
      procedure SetSingerOn(Singer: integer; Value: boolean);

      // Score of one singer. Changes Ini.JukeboxScore if necessary: hiding the
      // last score switches the option off, showing one switches it on.
      function IsScoreOn(Singer: integer): boolean;
      procedure SetScoreOn(Singer: integer; Value: boolean);

      // true if there is a score to show at the end of the song. Skipped: the
      // user skips the end, this only counts once everything has been sung.
      function HasResult(Skipped: boolean): boolean;
      // Elapsed: time since the summary was opened, Remaining: 1..0
      procedure DrawResult(Elapsed: cardinal; Remaining: real; Paused: boolean);
  end;

implementation

uses
  Math,
  sdl2,
  SysUtils,
  UCommon,
  UDraw,
  UGraphic,
  UGraphicClasses,
  UIni,
  ULanguage,
  UMusic,
  UNote,
  URecord,
  URenderer,
  UScreenJukebox,
  UText,
  UThemes;

const
  AREA_LEFT     = 15;
  AREA_RIGHT    = 785;
  AREA_TOP      = 12;  // without lyrics at the top of the screen
  ROW_MARGIN    = 8;
  MAX_ROW_H     = 100;
  MIN_ROW_H     = 40;
  SCORE_W       = 92;
  SCORE_H       = 40;
  MAX_STEP      = 7.5; // height of a halftone
  NOTES_LINGER  = 2;   // sec the notes stay after the end of their line
  MESSAGE_TIME  = 2500; // msec

function TJukeboxSinging.IsActive: boolean;
begin
  Result := fOpen and ((Ini.JukeboxNotes = 1) or (Ini.JukeboxScore = 1));
end;

function TJukeboxSinging.HasMicrophone: boolean;
var
  I: integer;
  State: TBooleanDynArray;
begin
  Result := false;
  AudioInputProcessor.CheckPlayersConfig(JUKEBOX_SINGERS, State);
  for I := 0 to High(State) do
    Result := Result or State[I];
end;

procedure TJukeboxSinging.Open;
var
  I: integer;
begin
  if (not fOpen) then
    fOldPlayersPlay := PlayersPlay;
  fOpen := true;
  fSongReady := false;
  fMessageTick := 0;

  // the microphones of both singers are needed, whatever was chosen for "Sing"
  PlayersPlay := JUKEBOX_SINGERS;
  if (Length(Player) < JUKEBOX_SINGERS) then
    SetLength(Player, JUKEBOX_SINGERS);
  for I := 0 to JUKEBOX_SINGERS - 1 do
    Player[I].Level := Ini.PlayerLevel[I];
  ResetScores;

  UpdateCapture;
end;

procedure TJukeboxSinging.Close;
begin
  if (not fOpen) then
    Exit;

  fOpen := false;
  fSongReady := false;
  UpdateCapture;
  ClearNotes(-1);
  PlayersPlay := fOldPlayersPlay;
end;

procedure TJukeboxSinging.UpdateCapture;
var
  I: integer;
  State: TBooleanDynArray;
  ColorsChanged: boolean;
begin
  // the score was switched on, but it is hidden for everyone who is shown
  if (Ini.JukeboxScore = 1) and (fScoreOption = 0) and
     (not IsScoreOn(0)) and (not IsScoreOn(1)) then
    for I := 0 to JUKEBOX_SINGERS - 1 do
      fScoreHidden[I] := false;
  fScoreOption := Ini.JukeboxScore;

  if (IsActive = fCapturing) then
    Exit;

  if (IsActive) then
  begin
    AudioInputProcessor.CheckPlayersConfig(JUKEBOX_SINGERS, State);
    for I := 0 to JUKEBOX_SINGERS - 1 do
      fHasMic[I] := State[I];

    // the party modes sing with other colors
    ColorsChanged := false;
    for I := 0 to JUKEBOX_SINGERS - 1 do
      if (Ini.SingColor[I] <> Ini.PlayerColor[I]) then
      begin
        Ini.SingColor[I] := Ini.PlayerColor[I];
        ColorsChanged := true;
      end;
    LoadSingScreenTextures(ColorsChanged);

    ClearNotes(-1);
    AudioInput.CaptureStart;
    fCapturing := true;
  end
  else
  begin
    AudioInput.CaptureStop;
    fCapturing := false;
    GoldenRec.KillAll;
  end;
end;

function TJukeboxSinging.TrackOf(Singer: integer): integer;
begin
  if (fDuet) then
    Result := Singer
  else
    Result := 0;
end;

// without a microphone, singer 2 would only repeat the notes of singer 1
function TJukeboxSinging.IsSingerShown(Singer: integer): boolean;
begin
  Result := (not fHidden[Singer]) and
    ((Singer = 0) or fDuet or fHasMic[Singer] or fHidden[0]);
end;

function TJukeboxSinging.IsSingerOn(Singer: integer): boolean;
begin
  Result := not fHidden[Singer];
end;

procedure TJukeboxSinging.SetSingerOn(Singer: integer; Value: boolean);
begin
  fHidden[Singer] := not Value;
  if (fHidden[0]) and (fHidden[1]) then
    fHidden[1 - Singer] := false;
  if (not fDuet) then
    fHiddenSolo := fHidden;
end;

function TJukeboxSinging.IsScoreOn(Singer: integer): boolean;
begin
  Result := (Ini.JukeboxScore = 1) and (not fHidden[Singer]) and (not fScoreHidden[Singer]);
end;

procedure TJukeboxSinging.SetScoreOn(Singer: integer; Value: boolean);
var
  I: integer;
begin
  if (Value) then
  begin
    // the other score stays off if none was shown
    if (Ini.JukeboxScore = 0) then
      for I := 0 to JUKEBOX_SINGERS - 1 do
        fScoreHidden[I] := true;
    Ini.JukeboxScore := 1;
    fScoreHidden[Singer] := false;
    SetSingerOn(Singer, true);
  end
  else
  begin
    fScoreHidden[Singer] := true;
    if (not IsScoreOn(0)) and (not IsScoreOn(1)) then
    begin
      Ini.JukeboxScore := 0;
      for I := 0 to JUKEBOX_SINGERS - 1 do
        fScoreHidden[I] := false;
    end;
  end;

  if (not fDuet) then
    fScoreHiddenSolo := fScoreHidden;
end;

// removes the sung notes of a track (-1: of all tracks)
procedure TJukeboxSinging.ClearNotes(Track: integer);
var
  I: integer;
begin
  for I := 0 to JUKEBOX_SINGERS - 1 do
    if (I <= High(Player)) and ((Track = -1) or (TrackOf(I) = Track)) then
    begin
      Player[I].LengthNote := 0;
      Player[I].HighNote := -1;
      SetLength(Player[I].Note, 0);
    end;
end;

procedure TJukeboxSinging.ResetScores;
var
  I: integer;
begin
  fScoredBeat := -1;
  for I := 0 to JUKEBOX_SINGERS - 1 do
  begin
    Player[I].ResetScores;
    Player[I].ScoreLast := 0;
    Player[I].LastSentencePerfect := false;
  end;
end;

procedure TJukeboxSinging.SongUnloaded;
begin
  fSongReady := false;
end;

procedure TJukeboxSinging.SongLoaded(Duet: boolean);
var
  Track, I: integer;
begin
  fDuet := Duet;
  // a duet always starts with the notes and the score of both singers
  for I := 0 to JUKEBOX_SINGERS - 1 do
  begin
    fHidden[I] := (not Duet) and fHiddenSolo[I];
    fScoreHidden[I] := (not Duet) and fScoreHiddenSolo[I];
  end;
  ResetScores;
  ClearNotes(-1);
  if (fCapturing) then
    GoldenRec.KillAll;

  for Track := 0 to JUKEBOX_SINGERS - 1 do
  begin
    fEmptyLines[Track] := 0;
    if (Track <= High(CurrentSong.Tracks)) then
      for I := 0 to High(CurrentSong.Tracks[Track].Lines) do
        if (CurrentSong.Tracks[Track].Lines[I].ScoreValue = 0) then
          Inc(fEmptyLines[Track]);
  end;
  fSongReady := true;
end;

procedure TJukeboxSinging.PositionChanged;
var
  I, FirstBeat: integer;
begin
  if (not fSongReady) then
    Exit;

  // forget the previous position: the beats that were skipped are not sung
  LyricsState.UpdateBeats();
  LyricsState.UpdateBeats();

  ClearNotes(-1);
  if (fCapturing) then
    GoldenRec.KillAll;

  FirstBeat := MaxInt;
  for I := 0 to JUKEBOX_SINGERS - 1 do
    with CurrentSong.Tracks[TrackOf(I)] do
      if (Length(Lines) > 0) and (Length(Lines[0].Notes) > 0) then
        FirstBeat := Min(FirstBeat, Lines[0].Notes[0].StartBeat);

  // back to the beginning: start again. After any other jump the score goes on,
  // and a part that is sung again does not count twice (see fScoredBeat).
  if (LyricsState.CurrentBeatD < FirstBeat) then
    ResetScores
  else
    for I := 0 to JUKEBOX_SINGERS - 1 do
      Player[I].ScoreLast := Player[I].Score + Player[I].ScoreGolden;
end;

procedure TJukeboxSinging.SentenceChanged(Track: integer);
begin
  ClearNotes(Track);
  if (fCapturing) then
    GoldenRec.SentenceChange(Track);
end;

procedure TJukeboxSinging.Detect;
var
  Track, I, LastBeat: integer;
begin
  if (not fCapturing) or (not fSongReady) or (LyricsState.CurrentBeatD < 0) or
     (LyricsState.CurrentBeatD <= LyricsState.OldBeatD) then
    Exit;

  for Track := 0 to TrackOf(JUKEBOX_SINGERS - 1) do
  begin
    NewNote(Track, fDuet, fScoredBeat + 1);

    // a new line may start before the end of the previous one
    for I := Max(0, CurrentSong.Tracks[Track].CurrentLine - 1) to CurrentSong.Tracks[Track].CurrentLine do
      with CurrentSong.Tracks[Track].Lines[I] do
        if (HighNote >= 0) then
        begin
          LastBeat := Notes[HighNote].StartBeat + Notes[HighNote].Duration;
          if (Max(LyricsState.OldBeatD, fScoredBeat) < LastBeat) and
             (LyricsState.CurrentBeatD >= LastBeat) then
            SentenceEnd(Track, I);
        end;
  end;

  fScoredBeat := Max(fScoredBeat, LyricsState.CurrentBeatD);
end;

// line bonus, with the same rules as in TScreenSingController.OnSentenceEnd
procedure TJukeboxSinging.SentenceEnd(Track, LineIndex: integer);
var
  I: integer;
  CurrentScore, MaxLineScore, Perfection: real;
begin
  if (CurrentSong.Tracks[Track].Lines[LineIndex].ScoreValue <= 0) then
    Exit;

  MaxLineScore := (MAX_SONG_SCORE - MAX_SONG_LINE_BONUS) *
    CurrentSong.Tracks[Track].Lines[LineIndex].ScoreValue / CurrentSong.Tracks[Track].ScoreValue;

  for I := 0 to JUKEBOX_SINGERS - 1 do
    if (TrackOf(I) = Track) then
    begin
      CurrentScore := Player[I].Score + Player[I].ScoreGolden;
      if (MaxLineScore <= 2) then
        Perfection := 1
      else
        Perfection := EnsureRange((CurrentScore - Player[I].ScoreLast) / (MaxLineScore - 2), 0, 1);

      Player[I].ScoreLine := Player[I].ScoreLine + Perfection * MAX_SONG_LINE_BONUS /
        (Length(CurrentSong.Tracks[Track].Lines) - fEmptyLines[Track]);
      Player[I].ScoreLast := CurrentScore;
    end;
end;

{ Singer 1 is just above the lyrics at the bottom, singer 2 at the top (in duets
  below the lyrics of singer 2), as the lyrics of both singers. }
procedure TJukeboxSinging.Draw(Lyrics, LyricsDuet: TLyricEngine);
var
  Singer, Rows: integer;
  Top, Bottom, Dummy, Height, Right: real;
  Changed, Shown: boolean;
  NewTop: array[0..JUKEBOX_SINGERS-1] of real;
begin
  if (not fCapturing) or (not fSongReady) then
    Exit;

  // space between the lyrics
  Lyrics.GetBounds(Bottom, Dummy);
  if (fDuet) then
    LyricsDuet.GetBounds(Dummy, Top)
  else
    Top := AREA_TOP - ROW_MARGIN;
  Top := Top + ROW_MARGIN;
  Bottom := Bottom - ROW_MARGIN;

  Rows := 0;
  for Singer := 0 to JUKEBOX_SINGERS - 1 do
    if IsSingerShown(Singer) then
      Inc(Rows);
  Height := EnsureRange((Bottom - Top - ROW_MARGIN * (Rows - 1)) / Rows, MIN_ROW_H, MAX_ROW_H);

  NewTop[0] := Bottom - Height;
  if (Rows = 1) and (not fDuet) then
    NewTop[1] := NewTop[0] // singer 2 alone: next to the lyrics
  else
    NewTop[1] := Top;
  Changed := false;
  for Singer := 0 to JUKEBOX_SINGERS - 1 do
  begin
    if (fRowTop[Singer] <> NewTop[Singer]) or (fRowHeight[Singer] <> Height) then
      Changed := true;
    fRowTop[Singer] := NewTop[Singer];
    fRowHeight[Singer] := Height;
  end;

  Renderer.Blend := true;

  if (Ini.JukeboxNotes = 1) then
  begin
    Right := AREA_RIGHT;
    if (Ini.JukeboxScore = 1) then
      Right := Right - SCORE_W - ROW_MARGIN;

    // the stars belong to the previous place of the notes, which also get
    // narrower or wider when the score is switched on or off
    if (Changed) or (fNotesRight <> Right) then
      GoldenRec.KillAll;
    fNotesRight := Right;

    for Singer := 0 to JUKEBOX_SINGERS - 1 do
    begin
      Shown := IsSingerShown(Singer) and DrawNotes(Singer, Right);
      if (fNotesShown[Singer]) and (not Shown) then
        GoldenRec.KillAll; // the stars must not stay without the notes
      fNotesShown[Singer] := Shown;
    end;

    if (Ini.EffectSing = 1) then
      GoldenRec.SpawnRec;
  end;

  if (Ini.JukeboxScore = 1) then
    for Singer := 0 to JUKEBOX_SINGERS - 1 do
      if IsSingerShown(Singer) and IsScoreOn(Singer) then
        DrawScore(Singer);
end;

// returns false if there is nothing to sing at the moment
function TJukeboxSinging.DrawNotes(Singer: integer; Right: real): boolean;
const
  // size of the notes for the levels easy, medium and hard, as in SingDraw
  NOTE_H: array[0..2] of real = (11, 8, 5);
  NOTE_W: array[0..2] of real = (6, 4, 3);
  STAFF_LINES = 6;
var
  Track, I, MinTone, MaxTone, Level: integer;
  Line: PLine;
  Now, Step, Size, BaseY, Y, Left: real;
begin
  Result := false;

  Track := TrackOf(Singer);
  if (Track > High(CurrentSong.Tracks)) or (Length(CurrentSong.Tracks[Track].Lines) = 0) then
    Exit;
  Line := @CurrentSong.Tracks[Track].Lines[CurrentSong.Tracks[Track].CurrentLine];

  MinTone := MaxInt;
  MaxTone := -MaxInt;
  for I := 0 to High(Line.Notes) do
    if (Line.Notes[I].NoteType <> ntFreestyle) then
    begin
      MinTone := Min(MinTone, Line.Notes[I].Tone);
      MaxTone := Max(MaxTone, Line.Notes[I].Tone);
    end;
  if (MinTone > MaxTone) then
    Exit; // nothing to sing

  // same delay as for the lyrics: nothing during a long break
  Now := LyricsState.GetCurrentTime();
  if (GetTimeFromBeat(Line.Notes[0].StartBeat) - Now > JUKEBOX_LYRICS_LEAD_TIME) or
     (Now - GetTimeFromBeat(Line.EndBeat) > NOTES_LINGER) then
    Exit;

  // keep the picture visible behind the notes, but the notes readable
  Renderer.DrawQuad(AREA_LEFT, fRowTop[Singer], 0, Right - AREA_LEFT, fRowHeight[Singer], 0, 0, 0, 0.35);
  if (Ini.NoteLines = 1) then
    for I := 1 to STAFF_LINES do
    begin
      Y := fRowTop[Singer] + fRowHeight[Singer] * I / (STAFF_LINES + 1);
      Renderer.DrawLine(AREA_LEFT, Y, Right, Y, 0, 1, Skin_P1_LinesR, Skin_P1_LinesG, Skin_P1_LinesB, 0.4);
    end;

  // all notes of the line fit into the row, its middle is the middle tone
  Step := Min(MAX_STEP, fRowHeight[Singer] / (MaxTone - MinTone + 4));
  Size := Max(0.5, Step / MAX_STEP);
  Level := EnsureRange(Player[Singer].Level, 0, 2);
  NotesH[Singer] := NOTE_H[Level] * Size;
  NotesW[Singer] := NOTE_W[Level] * Size;
  BaseY := fRowTop[Singer] + fRowHeight[Singer] / 2 +
    ((MinTone + MaxTone) / 2 - Line.BaseNote) * Step;

  Left := AREA_LEFT + 15;
  Right := Right - 15;
  SingDrawPlayerBGLine(Left, BaseY, Right, Track, Singer, Step * 2);
  SingDrawLine(Left, BaseY, Right, Track, Singer, Step * 2);
  SingDrawPlayerLine(Left, BaseY, Right - Left, Track, Singer, Step * 2);

  Result := true;
end;

// score in the color of the singer
procedure TJukeboxSinging.DrawScore(Singer: integer);
var
  Col: TRGB;
  X, Y, Ink: real;
  Points: UTF8String;
begin
  X := AREA_RIGHT - SCORE_W;
  if (Singer = 0) then
    Y := fRowTop[Singer] + fRowHeight[Singer] - SCORE_H
  else
    Y := fRowTop[Singer];

  Col := GetPlayerColor(Ini.PlayerColor[Singer]);
  Renderer.DrawQuad(X, Y, 0, SCORE_W, SCORE_H, Col.R, Col.G, Col.B, 0.85);

  // black or white text, depending on what is readable on the color
  if (0.3 * Col.R + 0.59 * Col.G + 0.11 * Col.B > 0.4) then
    Ink := 0
  else
    Ink := 1;

  if (fHasMic[Singer]) then
    Points := IntToStr(Player[Singer].ScoreTotalInt)
  else
    Points := '-'; // no microphone for this singer

  ResetFont;
  SetFontFamily(0);
  SetFontStyle(ftBold);
  SetFontItalic(false);
  SetFontSize(32);
  SetFontColor(Ink, Ink, Ink, 1);
  SetFontPos(X + (SCORE_W - TextWidth(Points)) / 2, Y + 3);
  PrintText(Points);
end;

// a singer who did not sing at all is only mentioned in duets. Without the
// score, a singer is mentioned as "not scored".
function TJukeboxSinging.IsInResult(Singer: integer): boolean;
begin
  Result := fHasMic[Singer] and (not fHidden[Singer]) and (fDuet or (Player[Singer].ScoreTotalInt > 0));
end;

function TJukeboxSinging.HasResult(Skipped: boolean): boolean;
var
  I, Track, LastBeat: integer;
begin
  Result := false;
  if (not fCapturing) or (not fSongReady) or (Ini.JukeboxScore = 0) then
    Exit;

  for I := 0 to JUKEBOX_SINGERS - 1 do
    if (IsScoreOn(I)) and (Player[I].ScoreTotalInt > 0) then
      Result := true;

  if (Skipped) then
    for Track := 0 to TrackOf(JUKEBOX_SINGERS - 1) do
    begin
      LastBeat := -1;
      for I := 0 to High(CurrentSong.Tracks[Track].Lines) do
        if (CurrentSong.Tracks[Track].Lines[I].ScoreValue > 0) then
          LastBeat := CurrentSong.Tracks[Track].Lines[I].EndBeat;
      if (fScoredBeat < LastBeat) then
        Result := false;
    end;
end;

procedure TJukeboxSinging.DrawResult(Elapsed: cardinal; Remaining: real; Paused: boolean);
const
  BAR_W = 400;
var
  I, Count: integer;
  Progress, X: real;
begin
  Renderer.Blend := true;
  Renderer.DrawQuad(0, 0, 0, RenderW, RenderH, 0, 0, 0, 0.8);

  ResetFont;
  SetFontFamily(0);
  SetFontStyle(ftBold);
  SetFontItalic(false);

  PrintCentered(Language.Translate('JUKEBOX_RESULT'), 30, 36, 1, 0.8, 0.2);
  PrintCentered(CurrentSong.Title, 75, 40, 1, 1, 1);
  PrintCentered(CurrentSong.Artist, 120, 26, 0.85, 0.85, 0.85);

  Count := 0;
  for I := 0 to JUKEBOX_SINGERS - 1 do
    if IsInResult(I) then
      Inc(Count);

  Progress := Min(1, Elapsed / JUKEBOX_RESULT_GROW_TIME);
  Progress := 1 - Sqr(1 - Progress);
  for I := 0 to JUKEBOX_SINGERS - 1 do
    if IsInResult(I) then
    begin
      if (Count = 1) then
        X := RenderW / 2
      else
        X := 215 + I * 370;
      DrawSingerResult(I, X, Progress);
    end;

  // time left before the next song
  if (not Paused) then
  begin
    Renderer.DrawQuad((RenderW - BAR_W) / 2, 528, 0, BAR_W, 6, 0.3, 0.3, 0.3, 1);
    Renderer.DrawQuad((RenderW - BAR_W) / 2, 528, 0, BAR_W * EnsureRange(Remaining, 0, 1), 6, 1, 0.8, 0.2, 1);
  end;
  PrintCentered(Language.Translate('JUKEBOX_RESULT_HINT'), 548, 18, 0.6, 0.6, 0.6);
end;

// name, score, rating and where the points come from
procedure TJukeboxSinging.DrawSingerResult(Singer: integer; CenterX, Progress: real);
const
  PANEL_W = 340;
  PANEL_H = 340;
  PANEL_Y = 170;
  BAR_H   = 14;
var
  Col: TRGB;
  Left, Ink: real;
  Name: UTF8String;

  procedure DrawRow(Y: real; const Caption: UTF8String; Points: integer);
  var
    Value: UTF8String;
  begin
    SetFontSize(24);
    SetFontColor(0.85, 0.85, 0.85, 1);
    SetFontPos(Left + 20, Y);
    PrintText(Caption);
    Value := IntToStr(Round(Points * Progress));
    SetFontColor(1, 1, 1, 1);
    SetFontPos(Left + PANEL_W - 20 - TextWidth(Value), Y);
    PrintText(Value);
  end;

  // same limits as on the score screen
  function Rating: UTF8String;
  begin
    case Player[Singer].ScoreTotalInt of
      0..2009:    Result := 'SING_SCORE_TONE_DEAF';
      2010..4009: Result := 'SING_SCORE_AMATEUR';
      4010..5009: Result := 'SING_SCORE_WANNABE';
      5010..6009: Result := 'SING_SCORE_HOPEFUL';
      6010..7509: Result := 'SING_SCORE_RISING_STAR';
      7510..8509: Result := 'SING_SCORE_LEAD_SINGER';
      8510..9009: Result := 'SING_SCORE_SUPERSTAR';
      else        Result := 'SING_SCORE_ULTRASTAR';
    end;
    Result := Language.Translate(Result);
  end;

begin
  Left := CenterX - PANEL_W / 2;
  Col := GetPlayerColor(Ini.PlayerColor[Singer]);
  if (0.3 * Col.R + 0.59 * Col.G + 0.11 * Col.B > 0.4) then
    Ink := 0
  else
    Ink := 1;

  Name := '';
  if (fDuet) then
    Name := Trim(CurrentSong.DuetNames[Singer]);
  if (Name = '') or (Name = 'P' + IntToStr(Singer + 1)) then
    Name := Format(Language.Translate('JUKEBOX_UPNEXT_SINGER'), [Singer + 1]);

  Renderer.DrawQuad(Left, PANEL_Y, 0, PANEL_W, PANEL_H, 0.12, 0.12, 0.12, 0.9);
  Renderer.DrawQuad(Left, PANEL_Y, 0, PANEL_W, 46, Col.R, Col.G, Col.B, 1);
  PrintCentered(Name, PANEL_Y + 6, 30, Ink, Ink, Ink, CenterX, PANEL_W - 20);

  if (not IsScoreOn(Singer)) then
  begin
    PrintCentered(Language.Translate('JUKEBOX_RESULT_NOT_SCORED'), PANEL_Y + 170, 34, 0.7, 0.7, 0.7, CenterX, PANEL_W - 20);
    Exit;
  end;

  PrintCentered(IntToStr(Round(Player[Singer].ScoreTotalInt * Progress)), PANEL_Y + 52, 64, 1, 1, 1, CenterX, PANEL_W - 20);
  Renderer.DrawQuad(Left + 20, PANEL_Y + 132, 0, PANEL_W - 40, BAR_H, 0.3, 0.3, 0.3, 1);
  Renderer.DrawQuad(Left + 20, PANEL_Y + 132, 0,
    (PANEL_W - 40) * EnsureRange(Player[Singer].ScoreTotalInt / MAX_SONG_SCORE, 0, 1) * Progress, BAR_H, Col.R, Col.G, Col.B, 1);
  if (Progress >= 1) then
    PrintCentered(Rating, PANEL_Y + 158, 34, 1, 0.8, 0.2, CenterX, PANEL_W - 20);

  DrawRow(PANEL_Y + 218, Language.Translate('SING_NOTES'), Player[Singer].ScoreInt);
  DrawRow(PANEL_Y + 254, Language.Translate('SING_GOLDEN_NOTES'), Player[Singer].ScoreGoldenInt);
  DrawRow(PANEL_Y + 290, Language.Translate('SING_PHRASE_BONUS'), Player[Singer].ScoreLineInt);
end;

procedure TJukeboxSinging.ShowMessage(const Text: UTF8String);
begin
  fMessage := Text;
  fMessageTick := SDL_GetTicks();
end;

procedure TJukeboxSinging.DrawMessage;
const
  BOX_H = 40;
var
  Width: real;
begin
  if (fMessageTick = 0) or (SDL_GetTicks() - fMessageTick > MESSAGE_TIME) then
    Exit;

  ResetFont;
  SetFontFamily(0);
  SetFontStyle(ftBold);
  SetFontItalic(false);
  SetFontSize(24);
  Width := TextWidth(fMessage) + 40;

  Renderer.Blend := true;
  Renderer.DrawQuad((RenderW - Width) / 2, (RenderH - BOX_H) / 2, 0, Width, BOX_H, 0, 0, 0, 0.7);
  SetFontColor(1, 1, 1, 1);
  SetFontPos((RenderW - Width) / 2 + 20, (RenderH - BOX_H) / 2 + 6);
  PrintText(fMessage);
end;

end.
