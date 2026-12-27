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
 *
 * $URL: $
 * $Id:  $
 *}

unit UScreenJukebox;

interface

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

{$I switches.inc}

uses
  UCommon,
  UDataBase,
  UFiles,
  UGraphicClasses,
  UHookableEvent,
  UIni,
  UJukeboxSinging,
  UJukeboxFilter,
  ULyrics,
  UMenu,
  UMusic,
  UPath,
  UPlaylist,
  URenderer,
  USingScores,
  USongs,
  UThemes,
  UTime,
  UVideo,
  UWebcam,
  sdl2,
  SysUtils,
  UText;

type
  TSongJukebox = class
  public
    Id: integer;

    // sorting methods
    Genre:      UTF8String;
    Edition:    UTF8String;
    Language:   UTF8String;
    Year:       Integer;

    Title:      UTF8String;
    Artist:     UTF8String;

  end;

  THandler = record
    changed:  boolean;
    change_time:  real;
  end;

  TLyricsSyncSource = class(TSyncSource)
    function GetClock(): real; override;
  end;

  TMusicSyncSource = class(TSyncSource)
    function GetClock(): real; override;
  end;

  TTimebarMode = (
    tbmCurrent,   // current song position
    tbmRemaining, // remaining time
    tbmTotal      // total time
  );

type
  TScreenJukebox = class(TMenu)
  private
    // move song
    MoveX, MoveY: real;
    MoveInicial, MoveFinal: integer;
    MoveSong: boolean;

    // items
    JukeboxStaticTimeProgress:       integer;
    JukeboxStaticTimeBackground:     integer;
    JukeboxStaticSongBackground:     integer;
    JukeboxStaticSongListBackground: integer;
    SongDescription:  array[0..9] of integer;
    SongDescriptionClone: integer;

    JukeboxStaticActualSongStatic: array of integer;
    JukeboxStaticActualSongCover:           integer;
    JukeboxTextActualSongArtist:            integer;
    JukeboxTextActualSongTitle:             integer;

    JukeboxSongListUp:   integer;
    JukeboxSongListDown: integer;

    // Jukebox SongMenu items
    JukeboxSongMenuPlayPause:            integer;
    JukeboxSongMenuPlaylist:             integer;
    JukeboxSongMenuOptions:              integer;
    JukeboxSongMenuNext:                 integer;
    JukeboxSongMenuPrevious:             integer;
    JukeboxStaticSongMenuTimeProgress:   integer;
    JukeboxStaticSongMenuTimeBackground: integer;
    JukeboxTextSongMenuTimeText:         integer;
    JukeboxStaticSongMenuBackground:     integer;

    SelectColR: real;
    SelectColG: real;
    SelectColB: real;

    JukeboxTextTimeText: integer;
    //JukeboxTextSongText: integer;

    tmpLyricsUpperY: real;
    tmpLyricsLowerY: real;
    //tmp_mouse: integer;

    JukeboxFindSong:       integer;
    JukeboxRepeatSongList: integer;
    JukeboxSongListOrder:  integer;
    JukeboxRandomSongList: integer;
    JukeboxFilterDecade:   integer;
    JukeboxFilterLanguage: integer;
    JukeboxFilterDuets:    integer;
    JukeboxListText:       integer;
    JukeboxCountText:      integer;
    JukeboxLyric:          integer;
    JukeboxOptions:        integer;
    JukeboxSongListClose:  integer;
    JukeboxSongListFixPin: integer;
    JukeboxPlayPause:      integer;

    Filter:         UTF8String;     // text of the search
    SongFilter:     TJukeboxFilter; // decade, language and duets

    FindSongList:   boolean;
    RepeatSongList: boolean;
    RandomMode:     boolean;
    OrderMode:      boolean;
    OrderType:      integer;
    SongListSorted: boolean; // the user chose an order, keep it when the list is filtered

    fShowVisualization: boolean;
    fShowWebcam:        boolean;
    fShowBackground:    boolean;

    fCurrentVideo: IVideo;
    fVideoClip:    IVideo;
    fLyricsSync:   TLyricsSyncSource;
    fMusicSync:    TMusicSyncSource;
    fTimebarMode:  TTimebarMode;

  protected
    eSongLoaded:       THookableEvent; //< event is called after lyrics of a song are loaded on OnShow
    Paused:            boolean; //pause Mod
    StartPaused:       boolean; // load the next song paused (no autoplay on start)
    NumEmptySentences: integer;

    // "up next" announcement between two songs: the next song is loaded, but
    // its music only starts when the announcement is over
    UpNextPending:     boolean;  // announce the song that is loaded next
    UpNextRemaining:   integer;  // time left in ms
    UpNextLastTick:    cardinal;

    procedure PlayMusicAnnounced(ID: integer);
    procedure UpdateUpNext;
    procedure DrawUpNext;

    // summary of the scores at the end of a song
    procedure StartResult;
    procedure UpdateResult;
    procedure LocateCurrentSong;
    procedure ApplySongFilter;
    procedure UpdateFilterButtons;
    procedure SetFilterCaption(ButtonID: integer; const Caption: UTF8String);

  public
    UpNextActive: boolean; // the announcement is on screen, the song waits
    ResultActive: boolean; // the scores of the song that ended are on screen
    ResultElapsed: cardinal; // time in ms the scores are shown, without pauses
    ResultLastTick: cardinal;
    ShowLyrics:  boolean;
    LyricsStart: boolean;

    CurrentSongList:     integer;
    LastTick:            cardinal;
    LastSongMenuTick:    cardinal;
    LastSongOptionsTick: cardinal;
    DoubleClickTime:     cardinal;
    CloseClickTime:      cardinal;
    SongListVisible:     boolean;
    SongListVisibleFix:  boolean;
    SongMenuVisible:     boolean;
    LastTickChangeSong:  cardinal;
    LastNowPlayingTick:  cardinal;
    MouseDownList:       cardinal;
    MoveDown:            boolean;
    MouseUpList:         cardinal;
    MoveUp:              boolean;

    JukeboxSongsList:     array of integer;
    JukeboxVisibleSongs:  array of integer;

    ActualInteraction:   integer;
    ListMin:             integer;
    CurrentSongID:       integer;

    //VideoAspect
    VideoAspectText:     integer;
    VideoAspectStatic:   integer;
    AspectHandler:       THandler;
    AspectCorrection:    TAspectCorrection;

    Tex_Background: TTexture;
    FadeOut: boolean;
    Lyrics:  TLyricEngine;
    // duet mode: second lyrics bar (top of the screen) for the part of singer 2.
    // In duet mode, Lyrics (bottom) shows singer 1 and LyricsDuet shows singer 2.
    LyricsDuet: TLyricEngine;
    DuetActive: boolean; // true if the current song is a duet and duet mode is enabled
    Singing: TJukeboxSinging; // notes and score of the singers (options)
    LyricsAlpha : real;
    StaticCover: integer;
    LyricHelper: TRGB;

    // vocals volume changed with the mouse wheel during playback
    VocalsVolumeWheelTick: cardinal; // time of the last wheel step (shows the volume on screen)
    VocalsVolumeSavePending: boolean; // config.ini must be saved once the wheel stops

    // passage marked with the M key, to be checked later
    ReviewKeyTick:  cardinal;   // last time the key was pressed (also when it is held)
    ReviewShowTick: cardinal;   // time of the message, 0: no message
    ReviewSaved:    boolean;
    ReviewPassage:  UTF8String;

    SideButtonHover: integer; // side button under the mouse, -1: none

    constructor Create; override;
    destructor Destroy; override;
    procedure OnShow; override;
    procedure OnShowFinish; override;
    procedure OnHide; override;

    function ParseInput(PressedKey: cardinal; CharCode: UCS4Char;
      PressedDown: boolean): boolean; override;
    function ParseMouse(MouseButton: Integer; BtnDown: Boolean; X, Y: integer): boolean; override;

    function Draw: boolean; override;
    procedure DrawBlackBars();

    procedure PlayMusic(ID: integer; ShowList: boolean);
    procedure WriteNowPlaying;
    procedure AddRequestedSongs;
    function HasNextSong: boolean;
    procedure RunRemoteCommands;
    procedure Play;
    procedure Finish;
    procedure NextSong(Skipped: boolean); // shows the scores first, if there are any
    procedure Pause; // toggle pause
    procedure StartUpNextSong; // end the announcement and start the song

    procedure OnSentenceChange(SentenceIndex: cardinal);  // for golden notes
    procedure OnSentenceChangeDuet(SentenceIndex: cardinal); // same for the part of singer 2

    procedure DeleteSong(Id: integer);
    procedure FilterSongList(Filter: UTF8String);
    procedure EndSongSearch(Selected: integer = -1);
    procedure GoToSongList(UpperLetter: UCS4Char);
    procedure SongListSort(Order: integer);
    procedure Sort(Order: integer);
    procedure Reset;

    procedure AddSongToJukeboxList(ID: integer);
    function FinishedMusic: boolean;

    procedure RefreshCover;
    procedure DrawPlaylist;
    procedure DrawMoveLine;
    procedure DrawSongInfo;
    procedure DrawSongMenu;
    function SideButtonCount: integer;
    function SideButtonAt(X, Y: integer): integer;
    procedure ClickSideButton(Index: integer);
    procedure DrawSideButtons;

    procedure ChangeTime(Time: real);
    procedure ChangeSongPosition(Start, Final: integer);
    procedure ChangeOrderList();
    procedure RandomList();
    procedure PrepareNextRandomSong();

    procedure PageDown(N: integer);
    procedure PageUp(N: integer);

    procedure ChangeVocalsVolumeByWheel(Delta: integer);
    procedure ChangeVocalsVolume(NewVolume: integer);
    procedure SaveVocalsVolumeIfPending(Force: boolean);
    procedure DrawVocalsVolume;

    procedure MarkForReview;
    procedure DrawReviewMark;

    procedure ChangeLyricPosition(N: integer);
    procedure UpdateLyricsSize;
    procedure SingingOptionsChanged;
    procedure ToggleSinging(var Option: integer; const Name: UTF8String);
    procedure SetSingerOn(Singer: integer; Value: boolean);
    procedure SetScoreOn(Singer: integer; Value: boolean);
    procedure ChangeVideoWidth(N: integer);
    procedure ChangeVideoHeight(N: integer);

    procedure LoadJukeboxSongOptions();
  end;

const
  ID='ID_041';   //for help system

// prints a line centered on CenterX (0: the middle of the screen), made
// smaller if it is wider than MaxWidth
procedure PrintCentered(const Line: UTF8String; Y, Size, R, G, B: real;
  CenterX: real = 0; MaxWidth: real = 740);

implementation

uses
  UBeatTimer,
  UDisplay,
  UDraw,
  UEveningHistory,
  UGraphic,
  UHelp,
  ULanguage,
  ULog,
  UMain,
  UMenuButton,
  UMenuInteract,
  UNote,
  UNowPlaying,
  USoiree,
  UParty,
  UReviewMarks,
  URecord,
  USkins,
  UScreenJukeboxOptions,
  USong,
  UUnicodeUtils,
  Classes,
  Math;

const
  MAX_TIME_PLAYLIST = 4000; // msec

  MAX_TIME_SONGDESC = 2000; // msec
  MAX_TIME_FADESONGDESC = 2000; // msec

  MAX_TIME_MOUSE_CHANGELIST = 300; // msec

  MAX_TIME_MOUSE_CLOSE = 500; // msec

  MAX_TIME_SONGMENU = 3000; // msec

  MAX_TIME_SONGOPTIONS = 3000; // msec

  RESULT_SHOW_TIME = 12000; // msec

  // vocals volume with the mouse wheel
  VOCALS_VOLUME_WHEEL_STEP = 5;    // percent per wheel step
  VOCALS_VOLUME_SHOW_TIME  = 1500; // msec the volume stays on screen
  VOCALS_VOLUME_FADE_TIME  = 500;  // msec
  VOCALS_VOLUME_SAVE_DELAY = 2000; // msec without wheel before config.ini is saved

  // passage marked with the M key
  REVIEW_KEY_DELAY = 1000; // msec without the key before it marks again
  REVIEW_SHOW_TIME = 2500; // msec the message stays on screen
  REVIEW_FADE_TIME = 500;  // msec

  // buttons on the right, shown together with the song menu
  SIDE_BUTTON_REVIEW = 0;
  SIDE_BUTTON_NOTES  = 1;
  SIDE_BUTTON_SCORE  = 2;
  SIDE_BUTTON_SINGER = 3; // singer 1, then singer 2
  // small buttons on the left of the singers: only the score
  SIDE_BUTTON_SINGER_SCORE = SIDE_BUTTON_SINGER + JUKEBOX_SINGERS;
  SIDE_BUTTON_COUNT  = SIDE_BUTTON_SINGER_SCORE + JUKEBOX_SINGERS;
  SIDE_BUTTON_X      = 685;
  SIDE_BUTTON_Y      = 202; // all of them fit between the notes of both singers
  SIDE_BUTTON_W      = 100;
  SIDE_BUTTON_SCORE_W = 60;
  SIDE_BUTTON_H      = 33;
  SIDE_BUTTON_STEP   = 37;
  // the buttons of the singers have the name of their color
  SIDE_BUTTON_CAPTION: array[0..2] of UTF8String =
    ('JUKEBOX_BUTTON_REVIEW', 'JUKEBOX_BUTTON_NOTES', 'JUKEBOX_BUTTON_SCORE');
  SIDE_BUTTON_KEY: array[0..SIDE_BUTTON_COUNT-1] of AnsiChar = ('m', 'n', 'c', 'b', 'r', #0, #0);

procedure TScreenJukebox.DrawMoveLine();
begin
  Renderer.DrawQuad(MoveX, MoveY, 0, Button[SongDescription[0]].Texture.W, 2, SelectColR, SelectColG, SelectColB, 1);
end;

procedure TScreenJukebox.DrawBlackBars();
var
  X, X1, Y, Y1, Z, H, W: double;
  QuadList: TQuadList;
begin
  fCurrentVideo.GetScreenPosition(X, Y, Z);
  SetLength(QuadList, 4);

  // Upper
  X1 := 0;
  Y1 := 0;
  H := Y + 1;
  W := 800;

  QuadList[0].X := X1;
  QuadList[0].Y := Y1;
  QuadList[0].Z := 0;
  QuadList[0].W := W;
  QuadList[0].H := H;
  QuadList[0].ColR := 0;
  QuadList[0].ColG := 0;
  QuadList[0].ColB := 0;
  QuadList[0].Alpha := 1;
  QuadList[0].Gradient := gdNone;

  // Bottom
  X1 := 0;
  Y1 := 600;
  H := Y + 1;
  W := 800;

  QuadList[1].X := X1;
  QuadList[1].Y := Y1;
  QuadList[1].Z := 0;
  QuadList[1].W := W;
  QuadList[1].H := H;
  QuadList[1].ColR := 0;
  QuadList[1].ColG := 0;
  QuadList[1].ColB := 0;
  QuadList[1].Alpha := 1;
  QuadList[1].Gradient := gdNone;

  // Left
  X1 := 0;
  Y1 := 0;
  H := 600;
  W := X + 1;

  QuadList[2].X := X1;
  QuadList[2].Y := Y1;
  QuadList[2].Z := 0;
  QuadList[2].W := W;
  QuadList[2].H := H;
  QuadList[2].ColR := 0;
  QuadList[2].ColG := 0;
  QuadList[2].ColB := 0;
  QuadList[2].Alpha := 1;
  QuadList[2].Gradient := gdNone;

  // Right
  X1 := 800;
  Y1 := 0;
  H := 600;
  W := X + 1;

  QuadList[3].X := X1;
  QuadList[3].Y := Y1;
  QuadList[3].Z := 0;
  QuadList[3].W := W;
  QuadList[3].H := H;
  QuadList[3].ColR := 0;
  QuadList[3].ColG := 0;
  QuadList[3].ColB := 0;
  QuadList[3].Alpha := 1;
  QuadList[3].Gradient := gdNone;

  Renderer.DrawQuads(QuadList);
end;

procedure TScreenJukebox.SongListSort(Order: integer);
begin

  case Order of
    1 : begin
          Button[JukeboxSongListOrder].Text[0].Text := Language.Translate('OPTION_VALUE_ARTIST');
          Sort(2);
          Sort(1);
        end;
    2 : begin
          Button[JukeboxSongListOrder].Text[0].Text := Language.Translate('OPTION_VALUE_TITLE');
          Sort(1);
          Sort(2);
        end;
    3 : begin
          Button[JukeboxSongListOrder].Text[0].Text := Language.Translate('OPTION_VALUE_EDITION');
          Sort(2);
          Sort(1);
          Sort(3);
        end;
    4 : begin
          Button[JukeboxSongListOrder].Text[0].Text := Language.Translate('OPTION_VALUE_GENRE');
          Sort(2);
          Sort(1);
          Sort(4);
        end;
    5 : begin
          Button[JukeboxSongListOrder].Text[0].Text := Language.Translate('OPTION_VALUE_LANGUAGE');
          Sort(2);
          Sort(1);
          Sort(5);
        end;
  end;

end;

procedure TScreenJukebox.Sort(Order: integer);
var
  I, J, X, Comp: integer;
  NotEnd: boolean;
begin

  for I:= 0 to High(JukeboxVisibleSongs) do
  begin
    J := I;
    X := JukeboxVisibleSongs[I];
    NotEnd := true;
    while (J > 0) and (NotEnd) do
    begin

      case Order of
        1 : Comp := UTF8CompareText(CatSongs.Song[X].Artist, CatSongs.Song[JukeboxVisibleSongs[J - 1]].Artist);
        2 : Comp := UTF8CompareText(CatSongs.Song[X].Title, CatSongs.Song[JukeboxVisibleSongs[J - 1]].Title);
        3 : Comp := UTF8CompareText(CatSongs.Song[X].Edition, CatSongs.Song[JukeboxVisibleSongs[J - 1]].Edition);
        4 : Comp := UTF8CompareText(CatSongs.Song[X].Genre, CatSongs.Song[JukeboxVisibleSongs[J - 1]].Genre);
        5 : Comp := UTF8CompareText(CatSongs.Song[X].Language, CatSongs.Song[JukeboxVisibleSongs[J - 1]].Language);
      end;

      if (Comp < 0) then
      begin
        JukeboxVisibleSongs[J] := JukeboxVisibleSongs[J - 1];
        J := J - 1;
      end
      else
        NotEnd := false;
    end;

    JukeboxVisibleSongs[J] := X;
  end;
end;

// TODO: this function does nothing?
procedure TScreenJukebox.GoToSongList(UpperLetter: UCS4Char);
begin
 {

  isCurrentPage := false;
  existNextSong := false;
  CurrentInteractionSong := ActualInteraction;

  for I := ActualInteraction + 1 to High(JukeboxVisibleSongs) do
  begin
    if (OrderType = 2) then
      SongDesc := CatSongs.Song[JukeboxSongsList[I]].TitleNoAccent
    else
      SongDesc := CatSongs.Song[JukeboxSongsList[I]].ArtistNoAccent;

    if (UTF8StartsText(UCS4ToUTF8String(UpperLetter), SongDesc)) then
    begin
      ActualInteraction := I;
      CurrentSongList := I;
      existNextSong := true;
      break;
    end

  end;

  // page songsid
        SetLength(JukeboxSongsListCurrentPage, 0);



  JukeboxSongsList[I]
        SetLength(JukeboxSongsListCurrentPage, Length(JukeboxSongsListCurrentPage) + 1);

        JukeboxSongsListCurrentPage[High(JukeboxSongsListCurrentPage)] := JukeboxVisibleSongs[I + ListMin];

  if (existNextSong) then
  begin
    while not (isCurrentPage) do
    begin

      for S := 0 to High(JukeboxSongsListCurrentPage) do
      begin
        if (JukeboxSongsListCurrentPage[S] = JukeboxSongsList[CurrentSongList]) then
        begin
          isCurrentPage := true;
          break;
        end;
      end;

      if not (isCurrentPage) then
      begin
        PageDown(10);
        ListMin := ListMin + 1;
      end;
    end;
  end;
  }

end;

procedure TScreenJukebox.FilterSongList(Filter: UTF8String);
var
  I: integer;
  Song: TSong;
  SongD: UTF8String;
begin
  Filter := LowerCase(TransliterateToASCII(UTF8Decode(Filter)));

  SetLength(JukeboxVisibleSongs, 0);
  for I := 0 to High(JukeboxSongsList) do
  begin
    Song := CatSongs.Song[JukeboxSongsList[I]];
    if (not FilterMatches(SongFilter, Song)) then
      Continue;

    if (Filter <> '') then
    begin
      SongD := Song.ArtistASCII + ' - ' + Song.TitleASCII;
      // "duo" finds the duets
      if (Song.isDuet) then
        SongD := SongD + ' - duo';
      if (not UTF8ContainsStr(SongD, Filter)) then
        Continue;
    end;

    SetLength(JukeboxVisibleSongs, Length(JukeboxVisibleSongs) + 1);
    JukeboxVisibleSongs[High(JukeboxVisibleSongs)] := JukeboxSongsList[I];
  end;

  // without a search this is the list that is played: it must be random or
  // sorted again
  if (Filter = '') then
  begin
    if (RandomMode) then
      RandomList()
    else
    begin
      if (OrderMode) and (SongListSorted) then
        SongListSort(OrderType);
      LocateCurrentSong;
    end;
  end;

  ActualInteraction := 0;
  Interaction := 0;
  ListMin := 0;

  Button[SongDescription[0]].SetSelect(false);
end;

// finds the place of the current song in the list. If the filters hide it, the
// next song is the first one of the list.
procedure TScreenJukebox.LocateCurrentSong;
var
  I: integer;
begin
  CurrentSongList := -1;
  for I := 0 to High(JukeboxVisibleSongs) do
    if (JukeboxVisibleSongs[I] = CurrentSongID) then
    begin
      CurrentSongList := I;
      Break;
    end;
end;

// shows and plays only the songs of the decade, language and duet filters
procedure TScreenJukebox.ApplySongFilter;
begin
  LastTick := SDL_GetTicks();
  UpdateFilterButtons;
  FilterSongList(Filter);
end;

procedure TScreenJukebox.SetFilterCaption(ButtonID: integer; const Caption: UTF8String);
begin
  // a theme without the filter buttons has no texts for them
  if (Length(Button[ButtonID].Text) > 0) then
    Button[ButtonID].Text[0].Text := Caption;
end;

procedure TScreenJukebox.UpdateFilterButtons;
begin
  SetFilterCaption(JukeboxFilterDecade, FilterDecadeCaption(SongFilter));
  SetFilterCaption(JukeboxFilterLanguage, FilterLanguageCaption(SongFilter));

  Button[JukeboxFilterDecade].SetSelect(SongFilter.Decade <> ANY_DECADE);
  Button[JukeboxFilterLanguage].SetSelect(SongFilter.Language <> '');
  Button[JukeboxFilterDuets].SetSelect(SongFilter.DuetsOnly);
end;


{ Ends the search and shows the whole list again. Otherwise "previous" and
  "next" only know the songs that were found, and the space bar goes to the
  search field. Selected: entry of the found songs to select in the whole list
  (-1: the current song). }
procedure TScreenJukebox.EndSongSearch(Selected: integer);
var
  I, SongID: integer;
begin
  if (FindSongList) then
  begin
    FindSongList := false;
    Button[JukeboxFindSong].SetSelect(false);
    Button[JukeboxFindSong].Text[0].Selected := false;
    SetTextInput(false);
  end;

  if (Filter = '') then
    Exit;

  SongID := CurrentSongID;
  if (Selected >= 0) and (Selected <= High(JukeboxVisibleSongs)) then
    SongID := JukeboxVisibleSongs[Selected];

  Filter := '';
  Button[JukeboxFindSong].Text[0].Text := '';
  FilterSongList('');

  for I := 0 to High(JukeboxVisibleSongs) do
  begin
    if (JukeboxVisibleSongs[I] = CurrentSongID) then
      CurrentSongList := I;

    if (JukeboxVisibleSongs[I] = SongID) then
    begin
      // the selected song is on the page of the list that is shown
      ActualInteraction := I;
      ListMin := Max(0, Min(I, High(JukeboxVisibleSongs) - 9));
      Interaction := I - ListMin;
    end;
  end;
end;

procedure TScreenJukebox.DeleteSong(Id: integer);
var
  ALength: Cardinal;
  TailElements: Cardinal;
  IndexVisibleSongs, IndexSongList, I: integer;
begin
  IndexVisibleSongs := Id;

  for I := 0 to High(JukeboxSongsList) do
  begin
    if (JukeboxVisibleSongs[IndexVisibleSongs] = JukeboxSongsList[I]) then
    begin
      IndexSongList := I;
      break;
    end;
  end;

  // visible songs
  ALength := Length(JukeboxVisibleSongs);
  Assert(ALength > 0);
  Assert(IndexVisibleSongs < ALength);
  Finalize(JukeboxVisibleSongs[IndexVisibleSongs]);
  TailElements := ALength - IndexVisibleSongs;
  if TailElements > 0 then
    Move(JukeboxVisibleSongs[IndexVisibleSongs + 1], JukeboxVisibleSongs[IndexVisibleSongs], SizeOf(integer) * TailElements);
  Initialize(JukeboxVisibleSongs[ALength - 1]);
  SetLength(JukeboxVisibleSongs, ALength - 1);

  // all playlist
  ALength := Length(JukeboxSongsList);
  Assert(ALength > 0);
  Assert(IndexSongList < ALength);
  Finalize(JukeboxSongsList[IndexSongList]);
  TailElements := ALength - IndexSongList;
  if TailElements > 0 then
    Move(JukeboxSongsList[IndexSongList + 1], JukeboxSongsList[IndexSongList], SizeOf(integer) * TailElements);
  Initialize(JukeboxSongsList[ALength - 1]);
  SetLength(JukeboxSongsList, ALength - 1);

  // the last song of the filters is gone: show the whole list again
  if (Length(JukeboxVisibleSongs) = 0) and (Filter = '') and FilterIsActive(SongFilter) then
  begin
    SongFilter := NO_JUKEBOX_FILTER;
    ApplySongFilter;
  end;
end;


procedure TScreenJukebox.ChangeLyricPosition(N: integer);
begin
  Lyrics.UpperLineY := Lyrics.UpperLineY + N;
  Lyrics.LowerLineY := Lyrics.LowerLineY + N;
end;

// applies the lyrics size of the options to the lyrics of both singers
procedure TScreenJukebox.UpdateLyricsSize;
const
  // biggest size with which the two rows of all lines of both singers fit on the screen
  MaxDuetSize = 160;
  // same with the notes of both singers between the lyrics
  MaxDuetSizeWithNotes = 130;
begin
  if (DuetActive) and (Ini.JukeboxNotes = 1) then
    Lyrics.Scale := Min(Ini.JukeboxLyricsSize, MaxDuetSizeWithNotes) / 100
  else if (DuetActive) then
    Lyrics.Scale := Min(Ini.JukeboxLyricsSize, MaxDuetSize) / 100
  else
    Lyrics.Scale := Ini.JukeboxLyricsSize / 100;

  LyricsDuet.Scale := Lyrics.Scale;
end;

// applies and saves the options of the notes and the score
procedure TScreenJukebox.SingingOptionsChanged;
begin
  Singing.UpdateCapture;
  UpdateLyricsSize;
  Ini.SaveJukeboxSinging;

  if (Singing.IsActive) and (not Singing.HasMicrophone) then
    Singing.ShowMessage(Language.Translate('JUKEBOX_NO_MICROPHONE'));
end;

// Option: Ini.JukeboxNotes or Ini.JukeboxScore
procedure TScreenJukebox.ToggleSinging(var Option: integer; const Name: UTF8String);
var
  Value: UTF8String;
begin
  Option := 1 - Option;
  if (Option = 1) then
    Value := 'OPTION_VALUE_ON'
  else
    Value := 'OPTION_VALUE_OFF';
  Value := Language.Translate(Name) + ' : ' + Language.Translate(Value);
  if (Option = 1) and (not Singing.HasMicrophone) then
    Value := Value + ' (' + Language.Translate('JUKEBOX_NO_MICROPHONE') + ')';

  SingingOptionsChanged;
  Singing.ShowMessage(Value);
end;

// name of the color of a singer (0 or 1), as chosen for the microphones
function SingerColorName(Singer: integer): UTF8String;
begin
  Result := IPlayerColorTranslated[EnsureRange(Ini.PlayerColor[Singer] - 1, 0, High(IPlayerColorTranslated))];
end;

// shows or hides the notes and the score of one singer
procedure TScreenJukebox.SetSingerOn(Singer: integer; Value: boolean);
var
  Shown: UTF8String;
  I: integer;
begin
  Singing.SetSingerOn(Singer, Value);

  Shown := '';
  for I := 0 to JUKEBOX_SINGERS - 1 do
    if (Singing.IsSingerOn(I)) then
    begin
      if (Shown <> '') then
        Shown := Shown + ' + ';
      Shown := Shown + SingerColorName(I);
    end;
  Singing.ShowMessage(Language.Translate('JUKEBOX_SINGERS_SHOWN') + ' : ' + Shown);
end;

// shows or hides the score of one singer, the notes stay
procedure TScreenJukebox.SetScoreOn(Singer: integer; Value: boolean);
var
  Shown: UTF8String;
  I: integer;
begin
  Singing.SetScoreOn(Singer, Value);

  Shown := '';
  for I := 0 to JUKEBOX_SINGERS - 1 do
    if (Singing.IsScoreOn(I)) then
    begin
      if (Shown <> '') then
        Shown := Shown + ' + ';
      Shown := Shown + SingerColorName(I);
    end;
  if (Shown = '') then
    Shown := Language.Translate('JUKEBOX_SONGOPTIONS_SCORE') + ' : ' + Language.Translate('OPTION_VALUE_OFF')
  else
  begin
    Shown := Language.Translate('JUKEBOX_SCORES_SHOWN') + ' : ' + Shown;
    if (not Singing.HasMicrophone) then
      Shown := Shown + ' (' + Language.Translate('JUKEBOX_NO_MICROPHONE') + ')';
  end;

  SingingOptionsChanged;
  Singing.ShowMessage(Shown);
end;

procedure TScreenJukebox.ChangeVideoWidth(N: integer);
var
  X, Y, Z: double;
begin
  fCurrentVideo.GetScreenPosition(X, Y, Z);
  fCurrentVideo.SetScreenPosition(X - (N/2), Y, Z);
  fCurrentVideo.SetWidth(fCurrentVideo.GetWidth + N);
end;

procedure TScreenJukebox.ChangeVideoHeight(N: integer);
var
  X, Y, Z: double;
begin
  fCurrentVideo.GetScreenPosition(X, Y, Z);
  fCurrentVideo.SetScreenPosition(X, Y - (N/2), Z);
  fCurrentVideo.SetHeight(fCurrentVideo.GetHeight + N);
end;

procedure TScreenJukebox.Reset;
begin
  CurrentSongList := 0;

  Interaction       := 0;
  ActualInteraction := 0;
  ListMin           := 0;
  //RepeatSongList    := false;
  RandomMode        := false;
  OrderMode         := true;
  FindSongList      := false;
  Filter            := '';
  SongFilter        := NO_JUKEBOX_FILTER;
  SongListSorted    := false;
  ShowLyrics        := true;

  UpdateFilterButtons;

  Button[JukeboxSongListOrder].SetSelect(true);

  case (Ini.Sorting) of
    5: begin
         OrderType := 1;
         Button[JukeboxSongListOrder].Text[0].Text := Language.Translate('OPTION_VALUE_ARTIST');
       end;
    6: begin
         OrderType := 2;
         Button[JukeboxSongListOrder].Text[0].Text := Language.Translate('OPTION_VALUE_TITLE');
       end;
    0: begin
         OrderType := 3;
         Button[JukeboxSongListOrder].Text[0].Text := Language.Translate('OPTION_VALUE_EDITION');
       end;
    1: begin
         OrderType := 4;
         Button[JukeboxSongListOrder].Text[0].Text := Language.Translate('OPTION_VALUE_GENRE');
       end;
    2: begin
         OrderType := 5;
         Button[JukeboxSongListOrder].Text[0].Text := Language.Translate('OPTION_VALUE_LANGUAGE');
       end;
    else
    begin
      OrderType := 1;
      OrderMode := false;
      Button[JukeboxSongListOrder].SetSelect(false);
      try
      Button[JukeboxSongListOrder].Text[0].Text := Language.Translate('OPTION_VALUE_ARTIST');
      finally
      end;

    end;
  end;

  Button[JukeboxFindSong].Text[0].Text := '';

  Button[JukeboxLyric].SetSelect(true);
  Button[JukeboxRandomSongList].SetSelect(false);
  Button[JukeboxRepeatSongList].SetSelect(false);
  Button[JukeboxFindSong].SetSelect(false);
  StopTextInput;
  Button[JukeboxPlayPause].SetSelect(false);
  Button[JukeboxFindSong].Text[0].Selected := false;
end;

procedure OnDeleteSong(Value: boolean; Data: Pointer);
begin
  Display.CheckOK := Value;

  if (Value) then
  begin
    Display.CheckOK := false;

    ScreenJukebox.DeleteSong(ScreenJukebox.ActualInteraction);
  end;
end;

procedure OnEscapeJukebox(Value: boolean; Data: Pointer);
begin
  Display.CheckOK := Value;
  if (Value) then
  begin
    Display.CheckOK := false;

    ScreenJukebox.RepeatSongList := false;
    ScreenJukebox.EndSongSearch;

    ScreenJukebox.CurrentSongList := High(ScreenJukebox.JukeboxVisibleSongs);

    ScreenJukebox.Finish;
    ScreenJukebox.FadeOut := true;

    AudioPlayback.PlaySound(SoundLib.Back);

  end;
end;

function TScreenJukebox.ParseMouse(MouseButton: integer; BtnDown: boolean; X, Y: integer): boolean;
var
  I, Max: integer;
  Time: real;
begin
  Result := true;

  //Jukebox Screen Extensions (Options)
  if (ScreenJukeboxOptions.Visible) then
  begin
    Result := ScreenJukeboxOptions.ParseMouse(MouseButton, BtnDown, X, Y);
    Exit;
  end;

  // mouse wheel while the song list is closed: change the vocals volume
  // (wheel up = louder, wheel down = quieter). With the song list open,
  // the wheel still scrolls the list.
  if BtnDown and (not SongListVisible) and
     ((MouseButton = SDL_BUTTON_WHEELUP) or (MouseButton = SDL_BUTTON_WHEELDOWN)) then
  begin
    if (MouseButton = SDL_BUTTON_WHEELUP) then
      ChangeVocalsVolumeByWheel(VOCALS_VOLUME_WHEEL_STEP)
    else
      ChangeVocalsVolumeByWheel(-VOCALS_VOLUME_WHEEL_STEP);
    Exit;
  end;

  LastTick := SDL_GetTicks();

  Max := 9;
  if (High(JukeboxVisibleSongs) < 9) then
    Max := High(JukeboxVisibleSongs);

  // transfer mousecords to the 800x600 raster we use to draw
  X := Round((X / (ScreenW / Screens)) * RenderW);
  if (X > RenderW) then
    X := X - RenderW;
  Y := Round((Y / ScreenH) * RenderH);

  if (SongListVisible) then
  begin
    // SetTextInput(Button[JukeboxFindSong].Selected);

    if (BtnDown) then //and (MouseButton = SDL_BUTTON_LEFT) then
    begin

      // move song
      if (Button[SongDescriptionClone].Visible) then
      begin
        Button[SongDescriptionClone].X := X;
        Button[SongDescriptionClone].Y := Y;
        Button[SongDescriptionClone].Text[0].X := X + Button[SongDescription[0]].Text[0].X - Button[SongDescription[0]].X;
        Button[SongDescriptionClone].Text[0].Y := Y + Button[SongDescription[0]].Text[0].Y - Button[SongDescription[0]].Y;

        //line position
        MoveSong := false;

        for I := 0 to Max do
        begin
          if InRegionX(X, Button[SongDescription[I]].GetMouseOverArea) then
            MoveSong := true;

          if InRegion(X, Y + Button[SongDescription[I]].Texture.H/2, Button[SongDescription[I]].GetMouseOverArea) then
          begin
            MoveX := Button[SongDescription[I]].Texture.X;
            MoveY := Button[SongDescription[I]].Texture.Y;
            MoveFinal := I + ListMin;
          end;
        end;

        if (MoveSong) and (Y >= Button[SongDescription[Max]].Texture.Y + Button[SongDescription[Max]].Texture.H/2) then
        begin
          MoveX := Button[SongDescription[Max]].Texture.X;
          MoveY := Button[SongDescription[Max]].Texture.Y + Button[SongDescription[Max]].Texture.H;
          MoveFinal := Max + ListMin + 1;
        end;

        if (MoveSong) and (Y >= Button[SongDescription[Max]].Texture.Y + Button[SongDescription[Max]].Texture.H) then
        begin
          MoveX := Button[SongDescription[Max]].Texture.X;
          MoveY := Button[SongDescription[Max]].Texture.Y + Button[SongDescription[Max]].Texture.H;
          MoveFinal := Max + ListMin + 1;

          if (MouseDownList = 0) then
            MouseDownList := SDL_GetTicks()
          else
          begin
            MoveDown := true;
          end;
        end
        else
        begin
          MouseDownList := 0;
          MoveDown := false;
        end;

        if (MoveSong) and (Y <= Button[SongDescription[0]].Texture.Y - Button[SongDescription[0]].Texture.H) then
        begin
          if (MouseUpList = 0) then
            MouseUpList := SDL_GetTicks()
          else
          begin
            MoveUp := true;
          end;
        end
        else
        begin
          MouseUpList := 0;
          MoveUp := false;
        end;
      end
      else
      begin
        //song scrolling with mousewheel
        if (MouseButton = SDL_BUTTON_WHEELDOWN) then
          Result := ParseInput(SDLK_PAGEDOWN, 0, true)

        else if (MouseButton = SDL_BUTTON_WHEELUP) then
          Result := ParseInput(SDLK_PAGEUP, 0, true)

        else
        begin
          // up/down songlist
          if InRegion(X, Y, Button[JukeboxSongListUp].GetMouseOverArea) then
          begin
            PageUp(10);
          end;

          if InRegion(X, Y, Button[JukeboxSongListDown].GetMouseOverArea) then
          begin
            PageDown(10);
          end;

          // change time
          if InRegion(X, Y, Text[JukeboxTextTimeText].GetMouseOverArea) then
          begin
            if (fTimebarMode = High(TTimebarMode)) then
              fTimebarMode := Low(TTimebarMode)
            else
              Inc(fTimebarMode);

            Ini.JukeboxTimebarMode := Ord(fTimebarMode);
            Ini.SaveJukeboxTimebarMode();
          end;

          // play or move song
          for I := 0 to Max do
          begin
            if InRegion(X, Y, Button[SongDescription[I]].GetMouseOverArea) then
            begin

              // start move song
              if not InRegion(X, Y, Button[SongDescription[Interaction]].GetMouseOverArea) then
              begin
                Button[SongDescriptionClone].X := X;
                Button[SongDescriptionClone].Y := Y;
                Button[SongDescriptionClone].Text[0].X := X + Button[SongDescription[I]].Text[0].X - Button[SongDescription[I]].X;
                Button[SongDescriptionClone].Text[0].Y := Y + Button[SongDescription[I]].Text[0].Y - Button[SongDescription[I]].Y;
                Button[SongDescriptionClone].Text[0].Text := CatSongs.Song[JukeboxVisibleSongs[Interaction + ListMin]].Artist + ' - ' + CatSongs.Song[JukeboxVisibleSongs[Interaction + ListMin]].Title;

                MoveX := Button[SongDescription[I]].Texture.X;
                MoveY := Button[SongDescription[I]].Texture.Y;
                MoveInicial := ListMin + Interaction;

                Button[SongDescriptionClone].Visible := true;
                Button[SongDescription[Interaction]].SetSelect(false);
              end
              else
              begin

                if (MouseButton = SDL_BUTTON_LEFT) then
                begin
                  if (SDL_GetTicks() - DoubleClickTime <= 500) then
                    Result := ParseInput(SDLK_RETURN, 0, true);

                  DoubleClickTime := SDL_GetTicks();
                end;

              end;
            end;
          end;

          // close songlist
          if InRegion(X, Y, Button[JukeboxSongListClose].GetMouseOverArea)then
          begin
            Result := ParseInput(SDLK_ESCAPE, 0, true);
            CloseClickTime := SDL_GetTicks();
            Button[JukeboxSongListClose].SetSelect(false);
          end;

          // fix songlist
          if InRegion(X, Y, Button[JukeboxSongListFixPin].GetMouseOverArea)then
          begin
            SongListVisibleFix := not SongListVisibleFix;

            if (SongListVisibleFix) then
              Ini.JukeboxSongMenu := 0
            else
              Ini.JukeboxSongMenu := 1;

            Ini.SaveJukeboxSongMenu;

            Button[JukeboxSongListFixPin].SetSelect(SongListVisibleFix);
          end;

          if InRegion(X, Y, Statics[JukeboxStaticTimeProgress].GetMouseOverArea) then
          begin
            Time := ((X - Statics[JukeboxStaticTimeProgress].Texture.X) * LyricsState.TotalTime)/(Statics[JukeboxStaticTimeProgress].Texture.W);

            ChangeTime(Time);
          end;

          if InRegion(X, Y, Button[JukeboxRepeatSongList].GetMouseOverArea) then
          begin
            RepeatSongList := not RepeatSongList;
            Button[JukeboxRepeatSongList].SetSelect(RepeatSongList);
          end;

          if InRegion(X, Y, Button[JukeboxSongListOrder].GetMouseOverArea) then
          begin
            ChangeOrderList();
          end;

          if InRegion(X, Y, Button[JukeboxRandomSongList].GetMouseOverArea) then
          begin
            RandomList();
          end;

          // filters: a right click goes back to the previous value
          if InRegion(X, Y, Button[JukeboxFilterDecade].GetMouseOverArea) then
          begin
            FilterStepDecade(SongFilter, JukeboxSongsList, MouseButton <> SDL_BUTTON_RIGHT);
            ApplySongFilter;
          end;

          if InRegion(X, Y, Button[JukeboxFilterLanguage].GetMouseOverArea) then
          begin
            FilterStepLanguage(SongFilter, JukeboxSongsList, MouseButton <> SDL_BUTTON_RIGHT);
            ApplySongFilter;
          end;

          if InRegion(X, Y, Button[JukeboxFilterDuets].GetMouseOverArea) then
          begin
            FilterToggleDuets(SongFilter, JukeboxSongsList);
            ApplySongFilter;
          end;

          if InRegion(X, Y, Button[JukeboxLyric].GetMouseOverArea) then
          begin
            ShowLyrics := not ShowLyrics;
            Button[JukeboxLyric].SetSelect(ShowLyrics);
          end;

          if InRegion(X, Y, Button[JukeboxPlayPause].GetMouseOverArea) then
          begin
            Pause;
            Button[JukeboxPlayPause].SetSelect(Paused);
          end;

          if InRegion(X, Y, Button[JukeboxFindSong].GetMouseOverArea) then
          begin
            FindSongList := not FindSongList;

            if (Filter = '') then
            begin
              if (FindSongList) then
                Button[JukeboxFindSong].Text[0].Text := ''
            end;

            Button[JukeboxFindSong].SetSelect(FindSongList);
            SetTextInput(FindSongList);

            if not (FindSongList) and (Length(JukeboxSongsList) <> Length(JukeboxVisibleSongs)) then
            begin
              FilterSongList('');
            end
            else
            begin
              if (Filter <> '') then
                FilterSongList(Filter);
            end;

            if (FindSongList) then
              Button[JukeboxFindSong].Text[0].Selected := true
            else
              Button[JukeboxFindSong].Text[0].Selected := false;

          end;

          if InRegion(X, Y, Button[JukeboxOptions].GetMouseOverArea) then
          begin
            SongMenuVisible := false;
            SongListVisible := false;
            StopTextInput;

            Button[JukeboxOptions].SetSelect(false);
            ScreenJukeboxOptions.Visible := true;

            LastSongOptionsTick := SDL_GetTicks();
          end;

        end;
      end;
    end
    else
    begin

      // change music position
      if (MoveSong) and (ListMin = 0) and (Y <= Button[SongDescription[0]].Texture.Y - Button[SongDescription[0]].Texture.H) then
      begin
        Interaction := 0;
        ActualInteraction := 0;
        Button[SongDescription[0]].SetSelect(true);

        MoveFinal := 0;
      end;

      if (Button[SongDescriptionClone].Visible) and (MoveSong) then
      begin
        if (MoveInicial > MoveFinal) then
          MoveInicial := MoveInicial + 1;

        ChangeSongPosition(MoveInicial, MoveFinal);

        DoubleClickTime := 0;
      end;

      Button[SongDescriptionClone].Visible := false;

      for I := 0 to Max do
      begin
        if InRegion(X, Y, Button[SongDescription[I]].GetMouseOverArea) then
        begin
          Interaction := I;
          ActualInteraction := ListMin + I;
          Button[SongDescription[I]].SetSelect(true);
        end
        else
        begin
          Button[SongDescription[I]].SetSelect(false);
        end;
      end;

      // hover
      if (High(JukeboxVisibleSongs) > 9) then
      begin
        if InRegion(X, Y, Button[JukeboxSongListUp].GetMouseOverArea) then
            Button[JukeboxSongListUp].SetSelect(true)
        else
            Button[JukeboxSongListUp].SetSelect(false);

        if InRegion(X, Y, Button[JukeboxSongListDown].GetMouseOverArea) then
            Button[JukeboxSongListDown].SetSelect(true)
        else
            Button[JukeboxSongListDown].SetSelect(false);
      end;

      if InRegion(X, Y, Button[JukeboxSongListClose].GetMouseOverArea) then
        Button[JukeboxSongListClose].SetSelect(true)
      else
        Button[JukeboxSongListClose].SetSelect(false);

      //hover fix pin
      if (not SongListVisibleFix) then
      begin
        if InRegion(X, Y, Button[JukeboxSongListFixPin].GetMouseOverArea) then
          Button[JukeboxSongListFixPin].SetSelect(true)
        else
          Button[JukeboxSongListFixPin].SetSelect(false);
      end;

      if InRegion(X, Y, Button[JukeboxSongListOrder].GetMouseOverArea) then
        Button[JukeboxSongListOrder].SetSelect(true)
      else
        Button[JukeboxSongListOrder].SetSelect(not RandomMode);

      if InRegion(X, Y, Button[JukeboxRandomSongList].GetMouseOverArea) then
        Button[JukeboxRandomSongList].SetSelect(true)
      else
        Button[JukeboxRandomSongList].SetSelect(RandomMode);

      if InRegion(X, Y, Button[JukeboxRepeatSongList].GetMouseOverArea) then
        Button[JukeboxRepeatSongList].SetSelect(true)
      else
        Button[JukeboxRepeatSongList].SetSelect(RepeatSongList);

      if InRegion(X, Y, Button[JukeboxFilterDecade].GetMouseOverArea) then
        Button[JukeboxFilterDecade].SetSelect(true)
      else
        Button[JukeboxFilterDecade].SetSelect(SongFilter.Decade <> ANY_DECADE);

      if InRegion(X, Y, Button[JukeboxFilterLanguage].GetMouseOverArea) then
        Button[JukeboxFilterLanguage].SetSelect(true)
      else
        Button[JukeboxFilterLanguage].SetSelect(SongFilter.Language <> '');

      if InRegion(X, Y, Button[JukeboxFilterDuets].GetMouseOverArea) then
        Button[JukeboxFilterDuets].SetSelect(true)
      else
        Button[JukeboxFilterDuets].SetSelect(SongFilter.DuetsOnly);

      if InRegion(X, Y, Button[JukeboxPlayPause].GetMouseOverArea) then
        Button[JukeboxPlayPause].SetSelect(true)
      else
        Button[JukeboxPlayPause].SetSelect(Paused);

      if InRegion(X, Y, Button[JukeboxLyric].GetMouseOverArea) then
        Button[JukeboxLyric].SetSelect(true)
      else
        Button[JukeboxLyric].SetSelect(ShowLyrics);

      if InRegion(X, Y, Button[JukeboxOptions].GetMouseOverArea) then
        Button[JukeboxOptions].SetSelect(true)
      else
        Button[JukeboxOptions].SetSelect(false);

      if InRegion(X, Y, Button[JukeboxFindSong].GetMouseOverArea) then
      begin
        Button[JukeboxFindSong].SetSelect(true);
        StartTextInput;
      end
      else
      begin
        Button[JukeboxFindSong].SetSelect(FindSongList);
        SetTextInput(FindSongList);
      end;

    end;
  end;

  SideButtonHover := SideButtonAt(X, Y);

  if (SongMenuVisible) then
  begin
    //songmenu visible
    if (BtnDown) and (MouseButton = SDL_BUTTON_LEFT) then
    begin
      ClickSideButton(SideButtonHover);

      if InRegion(X, Y, Button[JukeboxSongMenuPlayPause].GetMouseOverArea) then
        Result := ParseInput(SDLK_SPACE, 0, true);

      if InRegion(X, Y, Button[JukeboxSongMenuPrevious].GetMouseOverArea) then
        Result := ParseInput(SDLK_LEFT, 0, true);

      if InRegion(X, Y, Button[JukeboxSongMenuNext].GetMouseOverArea) then
        Result := ParseInput(SDLK_RIGHT, 0, true);

      if InRegion(X, Y, Button[JukeboxSongMenuPlaylist].GetMouseOverArea) then
      begin
        SongMenuVisible := false;
        SongListVisible := true;

        LastTick := SDL_GetTicks();
      end;

      if InRegion(X, Y, Statics[JukeboxStaticSongMenuTimeProgress].GetMouseOverArea) then
      begin
        Time := ((X - Statics[JukeboxStaticSongMenuTimeProgress].Texture.X) * LyricsState.TotalTime)/(Statics[JukeboxStaticSongMenuTimeProgress].Texture.W);

        ChangeTime(Time);
      end;

      // change time
      if InRegion(X, Y, Text[JukeboxTextSongMenuTimeText].GetMouseOverArea) then
      begin
        if (fTimebarMode = High(TTimebarMode)) then
          fTimebarMode := Low(TTimebarMode)
        else
          Inc(fTimebarMode);

        Ini.JukeboxTimebarMode := Ord(fTimebarMode);
        Ini.SaveJukeboxTimebarMode();
      end;

      if InRegion(X, Y, Button[JukeboxSongMenuOptions].GetMouseOverArea) then
      begin
        SongMenuVisible := false;
        SongListVisible := false;
        StopTextInput;

        Button[JukeboxSongMenuOptions].SetSelect(false);

        ScreenJukeboxOptions.Visible := true;

        LastSongOptionsTick := SDL_GetTicks();
      end;
    end
    else
    begin
      // hover
      if InRegion(X, Y, Button[JukeboxSongMenuPlayPause].GetMouseOverArea) then
        Button[JukeboxSongMenuPlayPause].SetSelect(true)
      else
        Button[JukeboxSongMenuPlayPause].SetSelect(Paused);

      if InRegion(X, Y, Button[JukeboxSongMenuPrevious].GetMouseOverArea) then
        Button[JukeboxSongMenuPrevious].SetSelect(true)
      else
        Button[JukeboxSongMenuPrevious].SetSelect(false);

      if InRegion(X, Y, Button[JukeboxSongMenuNext].GetMouseOverArea) then
        Button[JukeboxSongMenuNext].SetSelect(true)
      else
        Button[JukeboxSongMenuNext].SetSelect(false);

      if InRegion(X, Y, Button[JukeboxSongMenuPlaylist].GetMouseOverArea) then
        Button[JukeboxSongMenuPlaylist].SetSelect(true)
      else
        Button[JukeboxSongMenuPlaylist].SetSelect(false);

      if InRegion(X, Y, Button[JukeboxSongMenuOptions].GetMouseOverArea) then
        Button[JukeboxSongMenuOptions].SetSelect(true)
      else
        Button[JukeboxSongMenuOptions].SetSelect(false);
    end
  end;

  if (not(SongListVisible) and not(ScreenJukeboxOptions.Visible) and (SDL_GetTicks - CloseClickTime > MAX_TIME_MOUSE_CLOSE))
    or (not(SongListVisible) and not(ScreenJukeboxOptions.Visible) and (Y <= 5)) then
  begin
    if (SongListVisibleFix) then
    begin
      SongListVisible := true;
    end
    else
    begin
      SongMenuVisible := true;
      LastSongMenuTick := SDL_GetTicks();
    end;
    if MouseButton = SDL_BUTTON_RIGHT then
    begin
      ScreenPopupCheck.ShowPopup('MSG_END_JUKEBOX', OnEscapeJukebox, nil, true)
    end;
  end;
end;

{ Smart shuffle: the current song goes to the top of the list, then the songs
  not played yet this evening, then the others, without two songs of the same
  artist in a row. }
procedure TScreenJukebox.RandomList();
var
  I: integer;
  Songs: TShuffleSongs;
  Order: TIntegerArray;
  PrevArtist: UTF8String;
  CurrentVisible: boolean;
begin
  LastTick := SDL_GetTicks();

  Button[JukeboxRandomSongList].SetSelect(true);
  Button[JukeboxSongListOrder].SetSelect(false);

  RandomMode := true;
  OrderMode := false;

  if (Length(JukeboxVisibleSongs) = 0) then
    Exit;

  PrevArtist := '';
  if (CurrentSongID >= 0) and (CurrentSongID <= High(CatSongs.Song)) then
    PrevArtist := CatSongs.Song[CurrentSongID].ArtistASCII;

  // the current song may be hidden by the search
  CurrentVisible := false;
  SetLength(Songs, 0);
  for I := 0 to High(JukeboxVisibleSongs) do
  begin
    if (JukeboxVisibleSongs[I] = CurrentSongID) then
      CurrentVisible := true
    else
    begin
      SetLength(Songs, Length(Songs) + 1);
      with CatSongs.Song[JukeboxVisibleSongs[I]] do
      begin
        Songs[High(Songs)].ID := JukeboxVisibleSongs[I];
        Songs[High(Songs)].Artist := ArtistASCII;
        Songs[High(Songs)].Played := EveningIsPlayed(ArtistASCII, TitleASCII);
      end;
    end;
  end;

  Order := SmartShuffle(Songs, PrevArtist);

  if (CurrentVisible) then
  begin
    JukeboxVisibleSongs[0] := CurrentSongID;
    CurrentSongList := 0;
  end
  else
    CurrentSongList := -1; // the next song is the first one of the list

  for I := 0 to High(Order) do
    JukeboxVisibleSongs[CurrentSongList + 1 + I] := Order[I];
end;

{ Random mode, called when a song starts: makes sure that the song after the
  current one was not played yet this evening and is not of the same artist.
  Otherwise a better one is moved there. This is needed when the user picks a
  song in the middle of the list, so the songs before it are searched too. }
procedure TScreenJukebox.PrepareNextRandomSong();
var
  I, Step, Best, BestScore, Score, Song: integer;
begin
  if (not RandomMode) or (CurrentSongList < 0) or
     (CurrentSongList > High(JukeboxVisibleSongs)) then
    Exit;

  Best := -1;
  BestScore := 0;
  for Step := 1 to High(JukeboxVisibleSongs) do
  begin
    I := (CurrentSongList + Step) mod Length(JukeboxVisibleSongs);
    Song := JukeboxVisibleSongs[I];

    Score := 0;
    if (not EveningIsPlayed(CatSongs.Song[Song].ArtistASCII, CatSongs.Song[Song].TitleASCII)) then
      Score := 2
    else if (I < CurrentSongList) then
      Continue; // never go back to songs already played
    if (not SameArtist(CatSongs.Song[Song].ArtistASCII, CurrentSong.ArtistASCII)) then
      Inc(Score);

    if (Score > BestScore) then
    begin
      Best := I;
      BestScore := Score;
      if (Score = 3) then
        Break;
    end;
  end;

  if (Best < 0) then
    Exit;

  Song := JukeboxVisibleSongs[Best];
  if (Best > CurrentSongList) then
  begin
    for I := Best downto CurrentSongList + 2 do
      JukeboxVisibleSongs[I] := JukeboxVisibleSongs[I - 1];
  end
  else
  begin
    for I := Best to CurrentSongList - 1 do
      JukeboxVisibleSongs[I] := JukeboxVisibleSongs[I + 1];
    Dec(CurrentSongList);
  end;
  JukeboxVisibleSongs[CurrentSongList + 1] := Song;
end;

procedure TScreenJukebox.ChangeOrderList();
begin
  LastTick := SDL_GetTicks();

  Button[JukeboxRandomSongList].SetSelect(false);
  Button[JukeboxSongListOrder].SetSelect(true);

  if (OrderMode) then
  begin
    if (OrderType < 5) then
    begin
      OrderType := OrderType + 1;
    end
    else
      OrderType := 1;
  end;

  RandomMode := false;
  OrderMode := true;
  SongListSorted := true;

  SongListSort(OrderType);
end;

procedure TScreenJukebox.ChangeSongPosition(Start, Final: integer);
var
  I_Index, F_Index: integer;
  ALength: Cardinal;
  TailElements: Cardinal;
begin
  LastTick := SDL_GetTicks();

  I_Index := Start;
  F_Index := Final;
  ALength := Length(JukeboxVisibleSongs);

  //insert
  Assert(F_Index <= ALength);
  SetLength(JukeboxVisibleSongs, ALength + 1);
  Finalize(JukeboxVisibleSongs[ALength]);
  TailElements := ALength - F_Index;
  if TailElements > 0 then
    Move(JukeboxVisibleSongs[F_Index], JukeboxVisibleSongs[F_Index + 1], SizeOf(I_Index) * TailElements);
  Initialize(JukeboxVisibleSongs[F_Index]);
  JukeboxVisibleSongs[F_Index] := JukeboxVisibleSongs[I_Index];

  ALength := Length(JukeboxVisibleSongs);

  //delete
  Assert(ALength > 0);
  Assert(I_Index < ALength);
  Finalize(JukeboxVisibleSongs[I_Index]);
  TailElements := ALength - I_Index;
  if TailElements > 0 then
    Move(JukeboxVisibleSongs[I_Index + 1], JukeboxVisibleSongs[I_Index], SizeOf(F_Index) * TailElements);
  Initialize(JukeboxVisibleSongs[ALength - 1]);
  SetLength(JukeboxVisibleSongs, ALength - 1);
end;

procedure TScreenJukebox.ChangeTime(Time: real);
var
  Track: integer;
begin
  LastTick := SDL_GetTicks();

  // the song is over
  if (ResultActive) then
    Exit;

  AudioPlayback.Position := Time;

  // Time is already the position in the song file (#START is included),
  // so the video must not add CurrentSong.Start again
  if (Assigned(fCurrentVideo)) then
  begin
    fCurrentVideo.Position := CurrentSong.VideoGAP + Time;

    // a paused video does not load new frames: show the frame of the new
    // position now, otherwise the old picture stays until play is pressed
    if (Paused) and (not fShowVisualization) then
    begin
      fCurrentVideo.Pause; // the video pause is a toggle: resume...
      try
        fCurrentVideo.GetFrame(CurrentSong.VideoGAP + Time);
      except
      end;
      fCurrentVideo.Pause; // ...and pause again
    end;
  end;

  // correct lyric timer
  // (StartTime is the song gap in milliseconds: it must not change with the
  // new position, otherwise the lyrics run late by the jump time in ms)
  LyricsState.StartTime := CurrentSong.GAP;
  LyricsState.SetCurrentTime(Time);

  // empty the lyrics queues and fill them again for the new position right
  // away, so that the lyrics also follow the jump while the song is paused
  Lyrics.Clear(CurrentSong.BPM);
  LyricsDuet.Clear(CurrentSong.BPM);
  for Track := 0 to High(CurrentSong.Tracks) do
    CurrentSong.Tracks[Track].CurrentLine := 0;
  Singing.PositionChanged;
  SingJukebox(Self);
end;


// method for input parsing. if false is returned, getnextwindow
// should be checked to know the next window to load;

function TScreenJukebox.ParseInput(PressedKey: Cardinal; CharCode: UCS4Char;
  PressedDown: boolean): boolean;
var
  SDL_ModState: word;
  tmp: integer;
begin
  Result := true;

  //Jukebox Screen Extensions (Options)
  if (ScreenJukeboxOptions.Visible) then
  begin
    Result := ScreenJukeboxOptions.ParseInput(PressedKey, CharCode, PressedDown);
    Exit;
  end;

  SDL_ModState := SDL_GetModState and (KMOD_LSHIFT + KMOD_RSHIFT +
    KMOD_LCTRL + KMOD_RCTRL + KMOD_LALT + KMOD_RALT);

  if (PressedDown) then
  begin // key down
    // check normal keys

    if (FindSongList) and (SongListVisible) then
    begin
      if (IsPrintableChar(CharCode)) then
      begin

        {if not (FindSongList) then
        begin
          UpperLetter := UCS4UpperCase(CharCode);

          GoToSongList(UpperLetter);
        end
        else
        begin}

        LastTick := SDL_GetTicks();

        Button[JukeboxFindSong].Text[0].Text := Button[JukeboxFindSong].Text[0].Text +
                                          UCS4ToUTF8String(CharCode);

        Filter := Button[JukeboxFindSong].Text[0].Text;
        FilterSongList(Filter);
        Exit;
        {end;}
      end
    end
    else
    begin
      case PressedKey of
        SDLK_Q:
        begin
          // when not ask before exit then finish now
          if (Ini.AskbeforeDel <> 1) then
            Finish
          // else just pause and let the popup make the work
          else if not Paused then
            Pause;

          Result := false;
          Exit;
        end;

        // show visualization
        SDLK_V:
        begin
          if fShowWebcam then
          begin
            Webcam.Release;
            fShowWebCam:=false;
          end;
          if ((fShowBackground = true) and (Ini.VideoEnabled = 1) and CurrentSong.Video.IsSet())
                               or (fShowVisualization and not CurrentSong.Background.IsSet()) then //switch to video
          begin
            Log.LogStatus('decided to switch to video', 'UScreenSing.ParseInput');
            fShowBackground := false;
		    fShowWebCam := false;
            fCurrentVideo := nil;
            fShowVisualization := false;
            fCurrentVideo := fVideoClip;
            if (Assigned(fCurrentVideo)) then
               fCurrentVideo.Position := CurrentSong.VideoGAP + AudioPlayback.Position;
            Log.LogStatus('finished switching to video', 'UScreenSing.ParseInput');
          end
          else
          begin
            if fShowVisualization and CurrentSong.Background.IsSet() then
            begin //switch to Background only
              Log.LogStatus('decided to switch to background', 'UScreenSing.ParseInput');
              fShowBackground := true;
			  fShowWebCam := false;
              fCurrentVideo := nil;
              fShowVisualization := false;
              Log.LogStatus('finished switching to background', 'UScreenSing.ParseInput');
            end
            else
            begin //Video is currently visible, change to visualization
              Log.LogStatus('decided to switch to visualization', 'UScreenSing.ParseInput');
              fShowVisualization := true;
			  fShowWebCam := false;
              fCurrentVideo := Visualization.Open(PATH_NONE);
              fCurrentVideo.play;
              Log.LogStatus('finished switching to visualization', 'UScreenSing.ParseInput');
            end;
          end;
          Exit;
        end;

        // show Webcam
      SDLK_W:
      begin
        if (fShowWebCam = false) then
        begin
          fCurrentVideo := nil;
          fShowVisualization := false;
          fShowBackground := false;
          Webcam.Restart;
          if (Webcam.Capture = nil) then
          begin
            fShowWebCam := false;
            fShowBackground := true;
            ScreenPopupError.ShowPopup(Language.Translate('SING_OPTIONS_WEBCAM_NO_WEBCAM'))
          end
          else
            fShowWebCam := true;
        //  ChangeEffectLastTick := SDL_GetTicks;
        //  SelectsS[WebcamParamsSlide].Visible := true;
        //  LastTickFrame := SDL_GetTicks;
        end
        else
        begin
          Webcam.Release;
          fShowWebCam:=false;
        end;

        Exit;
      end;

        // allow search for songs
        SDLK_J:
        begin
          if (SongListVisible) then
          begin
            LastTick := SDL_GetTicks();
            FindSongList := not FindSongList;
            if (Filter = '') and (FindSongList) then
                Button[JukeboxFindSong].Text[0].Text := '';
            Button[JukeboxFindSong].SetSelect(FindSongList);
            SetTextInput(FindSongList);
            if FindSongList then
              FilterSongList(Filter)
            else
              FilterSongList('');
            Exit;
          end
          else
          begin
            SongListVisible := true;
            LastTick := SDL_GetTicks();
            FindSongList := true;
            if (Filter = '') then
                Button[JukeboxFindSong].Text[0].Text := '';
            Button[JukeboxFindSong].SetSelect(FindSongList);
            SetTextInput(FindSongList);
            FilterSongList(Filter);
            Exit;
          end;
        end;

        // skip intro
        SDLK_S:
        begin
          if (UpNextActive) then
            StartUpNextSong;

          if (AudioPlayback.Position < CurrentSong.gap / 1000 - 6) then
          begin
            AudioPlayback.SetPosition(CurrentSong.gap / 1000.0 - 5.0);
              if (Assigned(fCurrentVideo)) then
                 fCurrentVideo.Position := CurrentSong.VideoGAP + (CurrentSong.gap / 1000.0 - 5.0);
          end;
          Exit;
        end;

        // notes and score of the singers
        SDLK_N:
        begin
          ToggleSinging(Ini.JukeboxNotes, 'JUKEBOX_SONGOPTIONS_NOTES');
          Exit;
        end;

        SDLK_C:
        begin
          ToggleSinging(Ini.JukeboxScore, 'JUKEBOX_SONGOPTIONS_SCORE');
          Exit;
        end;

        // notes and score of singer 1 (blue), with shift only the score
        SDLK_B:
        begin
          if (SDL_ModState and (KMOD_LSHIFT or KMOD_RSHIFT) <> 0) then
            SetScoreOn(0, not Singing.IsScoreOn(0))
          else
            SetSingerOn(0, not Singing.IsSingerOn(0));
          Exit;
        end;

        // pause
        SDLK_P:
        begin
          Pause;
          Exit;
        end;

        // mark the passage that is playing, to check it later
        SDLK_M:
        begin
          MarkForReview;
          Exit;
        end;

        SDLK_R:
        begin
          if (SongListVisible) then
          begin
            RandomList();
          end
          else
          begin
            // notes and score of singer 2 (red), with shift only the score
            if (SDL_ModState and (KMOD_LSHIFT or KMOD_RSHIFT) <> 0) then
              SetScoreOn(1, not Singing.IsScoreOn(1))
            else
              SetSingerOn(1, not Singing.IsSingerOn(1));
            Exit;
          end;
        end;

        // toggle time display
        SDLK_T:
        begin
          LastTick := SDL_GetTicks();

          if (fTimebarMode = High(TTimebarMode)) then
            fTimebarMode := Low(TTimebarMode)
          else
            Inc(fTimebarMode);

          Ini.JukeboxTimebarMode := Ord(fTimebarMode);
          Ini.SaveJukeboxTimebarMode();

          Exit;
        end;
      end;
     end;

      // check special keys
     case PressedKey of
        SDLK_A:
        begin
          // change aspect ratio
          if (SDL_ModState = KMOD_LSHIFT) then
          begin
            if (AspectCorrection = acoCrop) then
              AspectCorrection := acoLetterBox
            else
            begin
              if (AspectCorrection = acoHalfway) then
                AspectCorrection := acoCrop
              else
              begin
                if (AspectCorrection = acoLetterBox) then
                  AspectCorrection := acoHalfway;
              end;
            end;
          end;
        end;

        SDLK_L:
        begin
          if (SDL_ModState = KMOD_LCTRL) then
          begin
            LastTick := SDL_GetTicks();

            ShowLyrics := not ShowLyrics;
            Button[JukeboxLyric].SetSelect(ShowLyrics);
            Exit;
          end;
        end;

        SDLK_O:
        begin
          if not (FindSongList) or not (SongListVisible) then
          begin
            ScreenJukeboxOptions.Visible := true;
            Button[JukeboxOptions].SetSelect(false);
            Exit;
          end;
        end;

        SDLK_S:
        begin

          if (SongListVisible) and (SDL_ModState = KMOD_LCTRL) then
          begin
            ChangeOrderList();
            Exit;
          end;

        end;

        // filters of the song list
        SDLK_D, SDLK_G, SDLK_U:
        begin
          if (SongListVisible) and (SDL_ModState = KMOD_LCTRL) then
          begin
            case PressedKey of
              SDLK_D: FilterStepDecade(SongFilter, JukeboxSongsList, true);
              SDLK_G: FilterStepLanguage(SongFilter, JukeboxSongsList, true);
              SDLK_U: FilterToggleDuets(SongFilter, JukeboxSongsList);
            end;
            ApplySongFilter;
            Exit;
          end;
        end;

        // repeat songlist
        SDLK_X:
        begin
          if (SDL_ModState = KMOD_LCTRL) then
          begin
            LastTick := SDL_GetTicks();

            RepeatSongList := not RepeatSongList;
            Button[JukeboxRepeatSongList].SetSelect(RepeatSongList);
            Exit;
          end;
        end;

        SDLK_F:
        begin

          if (SongListVisible) and (SDL_ModState = KMOD_LCTRL) then
          begin
            LastTick := SDL_GetTicks();

            FindSongList := not FindSongList;

            if (Filter = '') then
            begin
              if (FindSongList) then
                Button[JukeboxFindSong].Text[0].Text := ''
            end;

            Button[JukeboxFindSong].SetSelect(FindSongList);
            SetTextInput(FindSongList);

            if not (FindSongList) then
            begin
              Button[JukeboxFindSong].Text[0].Selected := false;
              FilterSongList('');
            end
            else
            begin
              Button[JukeboxFindSong].Text[0].Selected := true;
              FilterSongList(Filter);
            end;

            Exit;
          end;
        end;

        SDLK_R:
        begin

          if (SongListVisible) and (SDL_ModState = KMOD_LCTRL) then
          begin
            RandomList();
          end;
        end;

        SDLK_ESCAPE:
        begin
          if (SongListVisible) then
            SongListVisible := false
          else
            ScreenPopupCheck.ShowPopup('MSG_END_JUKEBOX', OnEscapeJukebox, nil, false)
        end;

        SDLK_BACKSPACE:
        begin

          if (FindSongList) and (SongListVisible) then
          begin
            LastTick := SDL_GetTicks();
            if (Filter = '') then
            begin
              FindSongList:=false;
              Button[JukeboxFindSong].SetSelect(FindSongList);
              SetTextInput(FindSongList);
              Exit;
            end;
            Button[JukeboxFindSong].Text[0].DeleteLastLetter();
            Filter := Button[JukeboxFindSong].Text[0].Text;
            FilterSongList(Filter);
          end
          else
          begin
            ScreenPopupCheck.ShowPopup('MSG_END_JUKEBOX', OnEscapeJukebox, nil, false)
          end;
        end;

        SDLK_SPACE:
        begin
          // also used by the play/pause button of the song menu
          if not (FindSongList and SongListVisible) then
            Pause;
        end;

        SDLK_TAB:
        begin
          if (SDL_ModState = KMOD_LCTRL) then // change visualization preset
          begin
            if fShowVisualization then
              fCurrentVideo.Position := now; // move to a random position

            if (fShowWebcam) then
            begin
              if (Ini.WebCamEffect < 10) then
                Ini.WebCamEffect := Ini.WebCamEffect + 1
              else
                Ini.WebCamEffect := 0;
            end;
          end
          else // show help popup
            ScreenPopupHelp.ShowPopup();
        end;

        SDLK_RETURN:
        begin
          if (SongListVisible) then
          begin
            LastTick := SDL_GetTicks();
            if (FindSongList) then
            begin
              FindSongList:=false;
              Button[JukeboxFindSong].SetSelect(FindSongList);
              SetTextInput(FindSongList);
            end;
            if (High(JukeboxVisibleSongs) < 0) then
            begin
              FilterSongList('');
            end;
            // go on with the whole list after a song found with the search
            EndSongSearch(ActualInteraction);
            CurrentSongList := ActualInteraction - 1;
            Finish;
            PlayMusic(CurrentSongList, True);
          end
          else if (ResultActive) then
            Finish
          else if (UpNextActive) then
            StartUpNextSong;
        end;

        SDLK_LEFT:
        begin

          if not (SongListVisible) and (CurrentSongList > 0) then
          begin
            CurrentSongList := CurrentSongList - 1;
            PlayMusic(CurrentSongList, false);
          end;

        end;

        SDLK_RIGHT:
        begin

          if (not SongListVisible) and (ResultActive or Singing.HasResult(true)) then
            NextSong(true)
          else if not (SongListVisible) and (CurrentSongList < High(JukeboxVisibleSongs)) then
          begin
            CurrentSongList := CurrentSongList + 1;
            PlayMusicAnnounced(CurrentSongList);
          end;

        end;

        SDLK_DELETE:
        begin
          if (SongListVisible) then
          begin
            ScreenPopupCheck.ShowPopup('JUKEBOX_DELETE_SONG', OnDeleteSong, nil, false)
          end;
        end;

        SDLK_PAGEDOWN:
        begin
          PageDown(10);
        end;

        SDLK_PAGEUP:
        begin
          PageUp(10);
        end;

        // up and down could be done at the same time,
        // but i don't want to declare variables inside
        // functions like this one, called so many times

        SDLK_DOWN:
        begin
          if (SongListVisible) then
          begin
            LastTick := SDL_GetTicks();

            if (SDL_ModState = KMOD_LCTRL) and (ActualInteraction < High(JukeboxVisibleSongs)) then
            begin
              Button[JukeboxSongListOrder].SetSelect(false);
              OrderMode := false;

              tmp := JukeboxVisibleSongs[ActualInteraction];
              JukeboxVisibleSongs[ActualInteraction] := JukeboxVisibleSongs[ActualInteraction + 1];
              JukeboxVisibleSongs[ActualInteraction + 1] := tmp;

              if (ActualInteraction + 1 = CurrentSongList) then
                CurrentSongList := CurrentSongList - 1
              else
              begin
                if (ActualInteraction = CurrentSongList) then
                  CurrentSongList := ActualInteraction + 1;
              end;
            end;

            if not(SDL_ModState = KMOD_LSHIFT) and not(SDL_ModState = KMOD_LALT) and (ActualInteraction < High(JukeboxVisibleSongs)) then
            begin
              ActualInteraction := ActualInteraction + 1;

              if (Interaction = 9) then
                ListMin := ListMin + 1
              else
                InteractInc;

            end;
          end;

          if not(SDL_ModState = KMOD_LALT) and not(SDL_ModState = KMOD_LSHIFT) and (not SongListVisible) then
          begin
            SongListVisible := true;
            LastTick := SDL_GetTicks();
          end;

        end;
        SDLK_UP:
        begin
          if (SongListVisible) and (ActualInteraction > 0) then
          begin
            LastTick := SDL_GetTicks();

            if (SDL_ModState = KMOD_LCTRL) and (ActualInteraction > 0) then
            begin
              Button[JukeboxSongListOrder].SetSelect(false);
              OrderMode := false;

              tmp := JukeboxVisibleSongs[ActualInteraction];
              JukeboxVisibleSongs[ActualInteraction] := JukeboxVisibleSongs[ActualInteraction - 1];
              JukeboxVisibleSongs[ActualInteraction - 1] := tmp;

              if (ActualInteraction - 1 = CurrentSongList) then
                CurrentSongList := CurrentSongList + 1
              else
              begin
                if (ActualInteraction = CurrentSongList) then
                  CurrentSongList := ActualInteraction - 1;
              end;
            end;

            if not(SDL_ModState = KMOD_LSHIFT) and not(SDL_ModState = KMOD_LALT) then
            begin
              ActualInteraction := ActualInteraction - 1;

              if (Interaction = 0) then
                ListMin := ListMin - 1
              else
                InteractDec;
            end;
          end;

          if not(SDL_ModState = KMOD_LALT) and not(SDL_ModState = KMOD_LSHIFT) and (not SongListVisible) then
          begin
            SongListVisible := true;
            LastTick := SDL_GetTicks();
          end;

        end;

      end;
    end;
end;

procedure TScreenJukebox.PageDown(N: integer);
begin
  if (SongListVisible) and (High(JukeboxVisibleSongs) > 9) then
  begin
    LastTick := SDL_GetTicks();

    if (ListMin + N + Interaction < High(JukeboxVisibleSongs) - 9) then
    begin
      ActualInteraction := ListMin + N + Interaction;
      ListMin := ListMin + N;
    end
    else
    begin
      ActualInteraction := High(JukeboxVisibleSongs);
      ListMin := High(JukeboxVisibleSongs) - 9;
      Interaction := 9;
    end;
  end;
end;

procedure TScreenJukebox.PageUp(N: integer);
begin
  if (SongListVisible) and (High(JukeboxVisibleSongs) > 9) then
  begin
    LastTick := SDL_GetTicks();

    if (ListMin - N > 0) then
    begin
      ActualInteraction := ListMin - N;
      ListMin := ListMin - N;

      if ListMin < 0 then
        ListMin := 0;
    end
    else
    begin
      ActualInteraction := 0;
      ListMin := 0;
      Interaction := 0;
    end;
  end;
end;

// pause mod
procedure TScreenJukebox.Pause;
begin
  // the song has not started yet: only hold the announcement (or the scores)
  if (UpNextActive) or (ResultActive) then
  begin
    Paused := not Paused;
    Button[JukeboxSongMenuPlayPause].SetSelect(Paused);
    Button[JukeboxPlayPause].SetSelect(Paused);
    Exit;
  end;

  if (not Paused) then  // enable pause
  begin
    // pause time
    Paused := true;

    LyricsState.Pause();

    // pause music
    AudioPlayback.Pause;

    // pause video
    if fCurrentVideo <> nil then
      fCurrentVideo.Pause;

  end
  else              // disable pause
  begin
    LyricsState.Start();

    // play music
    AudioPlayback.Play;

    // video
    if fCurrentVideo <> nil then
      fCurrentVideo.Pause;

    Paused := false;

    EveningMarkPlayed(CurrentSong.ArtistASCII, CurrentSong.TitleASCII);
  end;

  Button[JukeboxSongMenuPlayPause].SetSelect(Paused);
  Button[JukeboxPlayPause].SetSelect(Paused);

end;
// pause mod end

constructor TScreenJukebox.Create;
var
  I, PosY: integer;
begin
  inherited Create;

  SongListVisible := false;
  ListMin := 0;
  ShowLyrics := false;

  RightMbESC := false;

  fShowVisualization := false;
  fShowWebcam := false;
  fShowBackground := false;

  fCurrentVideo := nil;

  LoadFromTheme(Theme.Jukebox);

  Lyrics := TLyricEngine.Create(
      Theme.LyricBar.UpperX, Theme.LyricBar.UpperY, Theme.LyricBar.UpperW, Theme.LyricBar.UpperH,
      Theme.LyricBar.LowerX, Theme.LyricBar.LowerY, Theme.LyricBar.LowerW, Theme.LyricBar.LowerH);

  // lyrics of singer 2 for duet songs, shown at the top of the screen
  LyricsDuet := TLyricEngine.Create(
      Theme.LyricBarDuetP1.UpperX, Theme.LyricBarDuetP1.UpperY, Theme.LyricBarDuetP1.UpperW, Theme.LyricBarDuetP1.UpperH,
      Theme.LyricBarDuetP1.LowerX, Theme.LyricBarDuetP1.LowerY, Theme.LyricBarDuetP1.LowerW, Theme.LyricBarDuetP1.LowerH);
  DuetActive := false;

  Singing := TJukeboxSinging.Create;

  fLyricsSync := TLyricsSyncSource.Create();
  fMusicSync := TMusicSyncSource.Create();

  //Jukebox Items
  JukeboxStaticTimeProgress       := AddStaticColorRectangle(Theme.Jukebox.StaticTimeProgress);
  JukeboxStaticTimeBackground     := AddStatic(Theme.Jukebox.StaticTimeBackground);
  JukeboxStaticSongBackground     := AddStatic(Theme.Jukebox.StaticSongBackground);
  JukeboxStaticSongListBackground := AddStatic(Theme.Jukebox.StaticSongListBackground);

  JukeboxTextTimeText         := AddText(Theme.Jukebox.TextTimeText);

  PosY := Theme.Jukebox.SongDescription.Y;
  for I := 0 to 9 do
  begin
    Theme.Jukebox.SongDescription.Y := PosY + Theme.Jukebox.SongDescription.H * I;
    SongDescription[I] := AddButton(Theme.Jukebox.SongDescription);
  end;

  SongDescriptionClone := AddButton(Theme.Jukebox.SongDescription);

  Button[SongDescriptionClone].DeSelectTexture.ColR := Theme.Jukebox.SongDescription.ColR;
  Button[SongDescriptionClone].DeSelectTexture.ColG := Theme.Jukebox.SongDescription.ColG;
  Button[SongDescriptionClone].DeSelectTexture.ColB := Theme.Jukebox.SongDescription.ColB;
  Button[SongDescriptionClone].Visible := false;

  SelectColR := Theme.Jukebox.SongDescription.ColR;
  SelectColG := Theme.Jukebox.SongDescription.ColG;
  SelectColB := Theme.Jukebox.SongDescription.ColB;

  JukeboxFindSong := AddButton(Theme.Jukebox.FindSong);
  JukeboxRepeatSongList := AddButton(Theme.Jukebox.RepeatSongList);
  JukeboxSongListOrder := AddButton(Theme.Jukebox.SongListOrder);
  JukeboxRandomSongList := AddButton(Theme.Jukebox.RandomSongList);
  JukeboxLyric := AddButton(Theme.Jukebox.Lyric);
  JukeboxOptions := AddButton(Theme.Jukebox.Options);
  JukeboxSongListClose := AddButton(Theme.Jukebox.SongListClose);
  JukeboxSongListFixPin := AddButton(Theme.Jukebox.SongListFixPin);
  JukeboxPlayPause := AddButton(Theme.Jukebox.SongListPlayPause);
  JukeboxFilterDecade := AddButton(Theme.Jukebox.FilterDecade);
  JukeboxFilterLanguage := AddButton(Theme.Jukebox.FilterLanguage);
  JukeboxFilterDuets := AddButton(Theme.Jukebox.FilterDuets);

  Button[JukeboxFindSong].Selectable := false;
  Button[JukeboxRepeatSongList].Selectable := false;
  Button[JukeboxSongListOrder].Selectable := false;
  Button[JukeboxRandomSongList].Selectable := false;
  Button[JukeboxLyric].Selectable := false;
  Button[JukeboxSongListClose].Selectable := false;
  Button[JukeboxOptions].Selectable := false;
  Button[JukeboxSongListFixPin].Selectable := false;
  Button[JukeboxPlayPause].Selectable := false;
  Button[JukeboxFilterDecade].Selectable := false;
  Button[JukeboxFilterLanguage].Selectable := false;
  Button[JukeboxFilterDuets].Selectable := false;

  Button[JukeboxFindSong].Text[0].Writable := true;

  JukeboxListText  := AddText(Theme.Jukebox.TextListText);
  JukeboxCountText := AddText(Theme.Jukebox.TextCountText);

  StaticCover := AddStaticPosition(Theme.Jukebox.SongCover);

  SetLength(JukeboxStaticActualSongStatic, Length(Theme.Jukebox.StaticActualSongStatics));
  for I := 0 to High(Theme.Jukebox.StaticActualSongStatics) do
  begin
    JukeboxStaticActualSongStatic[I] := AddStatic(Theme.Jukebox.StaticActualSongStatics[i]);
  end;

  JukeboxStaticActualSongCover := AddStaticPosition(Theme.Jukebox.StaticActualSongCover);
  JukeboxTextActualSongArtist := AddText(Theme.Jukebox.TextActualSongArtist);
  JukeboxTextActualSongTitle := AddText(Theme.Jukebox.TextActualSongTitle);

  JukeboxSongListUp := AddButton(Theme.Jukebox.SongListUp);
  JukeboxSongListDown := AddButton(Theme.Jukebox.SongListDown);

  // Jukebox SongMenu Items
  JukeboxSongMenuPlayPause := AddButton(Theme.Jukebox.SongMenuPlayPause);
  JukeboxSongMenuNext      := AddButton(Theme.Jukebox.SongMenuNext);
  JukeboxSongMenuPrevious  := AddButton(Theme.Jukebox.SongMenuPrevious);
  JukeboxSongMenuPlaylist  := AddButton(Theme.Jukebox.SongMenuPlaylist);
  JukeboxSongMenuOptions   := AddButton(Theme.Jukebox.SongMenuOptions);

  Button[JukeboxSongMenuPlaylist].Selectable := false;
  Button[JukeboxSongMenuNext].Selectable := false;
  Button[JukeboxSongMenuPrevious].Selectable := false;
  Button[JukeboxSongMenuPlaylist].Selectable := false;
  Button[JukeboxSongMenuOptions].Selectable := false;

  JukeboxStaticSongMenuTimeProgress   := AddStaticColorRectangle(Theme.Jukebox.StaticSongMenuTimeProgress);
  JukeboxStaticSongMenuTimeBackground := AddStatic(Theme.Jukebox.StaticSongMenuTimeBackground);
  JukeboxTextSongMenuTimeText         := AddText(Theme.Jukebox.SongMenuTextTime);
  JukeboxStaticSongMenuBackground     := AddStatic(Theme.Jukebox.StaticSongMenuBackground);
end;

destructor TScreenJukebox.Destroy;
begin
  Tex_Background.Free;
  LyricsDuet.Free;
  Singing.Free;
  inherited;
end;

procedure TScreenJukebox.OnShow;
var
  Col: TRGB;
begin
  inherited;

  if not Help.SetHelpID(ID) then
    Log.LogWarn('No Entry for Help-ID ' + ID, 'ScreenJukebox');

  // songmenu
  if (Ini.JukeboxSongMenu = 1) then
    SongListVisibleFix := false
  else
    SongListVisibleFix := true;

  Button[JukeboxSongListFixPin].SetSelect(SongListVisibleFix);

  {**
  * Pause background music
  *}
  SoundLib.PauseBgMusic;

  FadeOut := false;

  Lyrics.UpperLineX := Theme.LyricBarJukebox.UpperX;
  Lyrics.UpperLineY := Theme.LyricBarJukebox.UpperY;
  Lyrics.UpperLineW := Theme.LyricBarJukebox.UpperW;
  Lyrics.UpperLineH := Theme.LyricBarJukebox.UpperH;

  Lyrics.LowerLineX := Theme.LyricBarJukebox.LowerX;
  Lyrics.LowerLineY := Theme.LyricBarJukebox.LowerY;
  Lyrics.LowerLineW := Theme.LyricBarJukebox.LowerW;
  Lyrics.LowerLineH := Theme.LyricBarJukebox.LowerH;

  tmpLyricsUpperY := Lyrics.UpperLineY;
  tmpLyricsLowerY := Lyrics.LowerLineY;

  Lyrics.FontFamily := Ini.JukeboxFont;
  Lyrics.FontStyle := Ini.JukeboxStyle;
  LyricsDuet.FontFamily := Ini.JukeboxFont;
  LyricsDuet.FontStyle := Ini.JukeboxStyle;

  case Ini.JukeboxStyle of
    0, 1: // regular/bold (non-outline) font
    begin
      Lyrics.LineColor_en.R := Skin_FontR;
      Lyrics.LineColor_en.G := Skin_FontG;
      Lyrics.LineColor_en.B := Skin_FontB;
      Lyrics.LineColor_en.A := 1;

      Lyrics.LineColor_dis.R := 0.2;
      Lyrics.LineColor_dis.G := 0.2;
      Lyrics.LineColor_dis.B := 0.2;
      Lyrics.LineColor_dis.A := 1;

      if (Ini.JukeboxSingLineColor = High(UIni.ISingLineColor)) then
        Col := GetJukeboxLyricOtherColor(0)
      else
        Col := GetLyricColor(Ini.JukeboxSingLineColor);

      Lyrics.LineColor_act.R := Col.R; //0.02;
      Lyrics.LineColor_act.G := Col.G; //0.6;
      Lyrics.LineColor_act.B := Col.B; //0.8;
      Lyrics.LineColor_act.A := 1;
    end;
    2: // outline fonts
    begin
      if (Ini.JukeboxSingLineColor = High(UIni.ISingLineColor)) then
        Col := GetJukeboxLyricOtherColor(0)
      else
        Col := GetLyricColor(Ini.JukeboxSingLineColor);
      Lyrics.LineColor_act.R := Col.R;
      Lyrics.LineColor_act.G := Col.G;
      Lyrics.LineColor_act.B := Col.B;
      Lyrics.LineColor_act.A := 1;

      if (Ini.JukeboxActualLineColor = High(UIni.IActualLineColor)) then
        Col := GetJukeboxLyricOtherColor(1)
      else
        Col := GetLyricGrayColor(Ini.JukeboxActualLineColor);
      Lyrics.LineColor_en.R := Col.R;
      Lyrics.LineColor_en.G := Col.G;
      Lyrics.LineColor_en.B := Col.B;
      Lyrics.LineColor_en.A := 1;

      if (Ini.JukeboxNextLineColor = High(UIni.INextLineColor)) then
        Col := GetJukeboxLyricOtherColor(2)
      else
        Col := GetLyricGrayColor(Ini.JukeboxNextLineColor);
      Lyrics.LineColor_dis.R := Col.R;
      Lyrics.LineColor_dis.G := Col.G;
      Lyrics.LineColor_dis.B := Col.B;
      Lyrics.LineColor_dis.A := 1;
    end;
  end; // case

  SongMenuVisible := false;
  SongListVisible := true;

  Singing.Open;

  Log.LogStatus('End', 'OnShow');
end;

procedure TScreenJukebox.OnShowFinish();
begin
  Reset;

  // do not start a song automatically when the jukebox opens:
  // the first song is loaded but stays paused until the user presses play
  StartPaused := true;
  PlayMusic(0, true);
  StartPaused := false;
end;

procedure TScreenJukebox.Play();
begin

    //AudioPlayback.Position := CurrentSong.Start;
    AudioPlayback.Position := LyricsState.GetCurrentTime();

  // set time
  if (CurrentSong.Finish > 0) then
    LyricsState.TotalTime := CurrentSong.Finish / 1000
  else
  begin
      LyricsState.TotalTime := AudioPlayback.Length;
  end;

  LyricsState.UpdateBeats();

  // synchronize music
    if (Ini.SyncTo = Ord(stLyrics)) then
      AudioPlayback.SetSyncSource(fLyricsSync)
    else
      AudioPlayback.SetSyncSource(nil);

    // synchronize lyrics (do not set this before AudioPlayback is initialized)
    if (Ini.SyncTo = Ord(stMusic)) then
      LyricsState.SetSyncSource(fMusicSync)
    else
      LyricsState.SetSyncSource(nil);

  if (StartPaused) then
  begin
    // jukebox just opened: keep the song paused, the user starts it with play
    StartPaused := false;
    Paused := true;

    if fCurrentVideo <> nil then
      fCurrentVideo.Pause;

    Button[JukeboxSongMenuPlayPause].SetSelect(Paused);
    Button[JukeboxPlayPause].SetSelect(Paused);
  end
  else if (UpNextPending) and (IJukeboxUpNextSeconds[Ini.JukeboxUpNext] > 0) then
  begin
    // announce the song first, StartUpNextSong starts it
    UpNextActive := true;
    UpNextRemaining := IJukeboxUpNextSeconds[Ini.JukeboxUpNext] * 1000;
    UpNextLastTick := SDL_GetTicks();
  end
  else
  begin
    // start lyrics
    LyricsState.Start(true);

    // start music
    AudioPlayback.Play();
  end;

  // start timer
  CountSkipTimeSet;

  LastTick := SDL_GetTicks();
  LastTickChangeSong := SDL_GetTicks();
  LyricsStart := false;

end;

// load a song and announce it before it starts
procedure TScreenJukebox.PlayMusicAnnounced(ID: integer);
begin
  UpNextPending := true;
  PlayMusic(ID, false);
  UpNextPending := false;
end;

procedure TScreenJukebox.StartUpNextSong;
begin
  UpNextActive := false;
  Paused := false;
  Button[JukeboxSongMenuPlayPause].SetSelect(Paused);
  Button[JukeboxPlayPause].SetSelect(Paused);

  LyricsState.Start(true);
  AudioPlayback.Play();
end;

procedure TScreenJukebox.UpdateUpNext;
var
  Tick: cardinal;
begin
  Tick := SDL_GetTicks();
  if (not Paused) then
    UpNextRemaining := UpNextRemaining - integer(Tick - UpNextLastTick);
  UpNextLastTick := Tick;

  if (UpNextRemaining <= 0) then
    StartUpNextSong;
end;

procedure PrintCentered(const Line: UTF8String; Y, Size, R, G, B: real;
  CenterX: real; MaxWidth: real);
var
  Width: real;
begin
  SetFontSize(Size);
  Width := TextWidth(Line);
  if (Width > MaxWidth) then
  begin
    // keep the middle of the line at the same height
    Y := Y + Size * (1 - MaxWidth / Width) / 2;
    SetFontSize(Size * MaxWidth / Width);
    Width := TextWidth(Line);
  end;
  SetFontColor(R, G, B, 1);
  if (CenterX = 0) then
    CenterX := RenderW / 2;
  SetFontPos(CenterX - Width / 2, Y);
  PrintText(Line);
end;

// true if the artist of the song is just the names of both singers, such as
// "A & B" or "A feat. B" for the singers A and B
function ArtistIsBothSingers(Song: TSong): boolean;
const
  JOINING_WORDS: array[0..10] of string =
    ('&', '+', '/', 'x', 'and', 'et', 'feat', 'ft', 'featuring', 'with', 'avec');
var
  Rest, Name: UTF8String;
  I, Track: integer;
begin
  Rest := LowerCase(Song.ArtistASCII);
  Result := false;
  for Track := 0 to 1 do
  begin
    Name := LowerCase(Trim(TransliterateToASCII(UTF8Decode(Song.DuetNames[Track]))));
    I := Pos(Name, Rest);
    if (Name = '') or (I = 0) then
      Exit;
    Delete(Rest, I, Length(Name));
    Insert(' ', Rest, I);
  end;

  // is there something else than joining words left?
  Rest := ' ' + StringReplace(StringReplace(Rest, '.', ' ', [rfReplaceAll]), ',', ' ', [rfReplaceAll]) + ' ';
  for I := 0 to High(JOINING_WORDS) do
    Rest := StringReplace(Rest, ' ' + JOINING_WORDS[I] + ' ', ' ', [rfReplaceAll]);
  Result := (Trim(Rest) = '');
end;

// name of a singer of the duet and, below it, the color of the microphone:
// the lyrics of this singer have the same color
procedure DrawUpNextSinger(Song: TSong; Track: integer; CenterX, Y: real);
const
  MAX_WIDTH = 350;
  BOX_WIDTH = 190;
  BOX_HEIGHT = 34;
var
  Name, Mic: UTF8String;
  Col: TRGB;
  Ink: real;
begin
  Name := Trim(Song.DuetNames[Track]);
  if (Name = '') or (Name = 'P' + IntToStr(Track + 1)) then
    Name := Format(Language.Translate('JUKEBOX_UPNEXT_SINGER'), [Track + 1]);
  PrintCentered(Name, Y, 32, 1, 1, 1, CenterX, MAX_WIDTH);

  Col := GetPlayerColor(Ini.PlayerColor[Track]);
  Renderer.DrawQuad(CenterX - BOX_WIDTH / 2, Y + 42, 0, BOX_WIDTH, BOX_HEIGHT, Col.R, Col.G, Col.B, 1);

  // black or white text, depending on what is readable on the color
  if (0.3 * Col.R + 0.59 * Col.G + 0.11 * Col.B > 0.4) then
    Ink := 0
  else
    Ink := 1;
  Mic := Format(Language.Translate('JUKEBOX_UPNEXT_MIC'),
    [UTF8LowerCase(SingerColorName(Track))]);
  PrintCentered(Mic, Y + 47, 22, Ink, Ink, Ink, CenterX, BOX_WIDTH - 10);
end;

procedure TScreenJukebox.DrawUpNext;
const
  BAR_WIDTH = 400;
var
  Cover: TTexture;
  Line: UTF8String;
  Progress, CoverSize: real;
begin
  // a duet needs room for the singers
  if (DuetActive) then
    CoverSize := 170
  else
    CoverSize := 210;

  Renderer.Blend := true;
  Renderer.DrawQuad(0, 0, 0, RenderW, RenderH, 0, 0, 0, 0.8);

  Cover := Statics[JukeboxStaticActualSongCover].Texture.Clone;
  try
    Cover.X := (RenderW - CoverSize) / 2;
    if (DuetActive) then
      Cover.Y := 95
    else
      Cover.Y := 105;
    Cover.W := CoverSize;
    Cover.H := CoverSize;
    Cover.Alpha := 1;
    Renderer.DrawTexture(Cover);
  finally
    Cover.Free;
  end;

  ResetFont;
  SetFontFamily(0);
  SetFontStyle(ftBold);
  SetFontItalic(false);

  PrintCentered(Language.Translate('JUKEBOX_UPNEXT'), 45, 40, 1, 0.8, 0.2);
  if (DuetActive) then
  begin
    if (ArtistIsBothSingers(CurrentSong)) then
      PrintCentered(CurrentSong.Title, 293, 50, 1, 1, 1)
    else
    begin
      PrintCentered(CurrentSong.Title, 272, 46, 1, 1, 1);
      PrintCentered(CurrentSong.Artist, 323, 30, 0.85, 0.85, 0.85);
    end;
    DrawUpNextSinger(CurrentSong, 0, 215, 372);
    DrawUpNextSinger(CurrentSong, 1, 585, 372);
  end
  else
  begin
    PrintCentered(CurrentSong.Title, 325, 50, 1, 1, 1);
    PrintCentered(CurrentSong.Artist, 380, 36, 0.85, 0.85, 0.85);
  end;

  if (Paused) then
    Line := Language.Translate('JUKEBOX_UPNEXT_PAUSED')
  else
    Line := Format(Language.Translate('JUKEBOX_UPNEXT_START_IN'), [Max(0, Ceil(UpNextRemaining / 1000))]);
  PrintCentered(Line, 470, 36, 1, 0.8, 0.2);

  // time left before the music starts
  Progress := EnsureRange(UpNextRemaining / (IJukeboxUpNextSeconds[Ini.JukeboxUpNext] * 1000), 0, 1);
  Renderer.DrawQuad((RenderW - BAR_WIDTH) / 2, 522, 0, BAR_WIDTH, 6, 0.3, 0.3, 0.3, 1);
  Renderer.DrawQuad((RenderW - BAR_WIDTH) / 2, 522, 0, BAR_WIDTH * Progress, 6, 1, 0.8, 0.2, 1);

  PrintCentered(Language.Translate('JUKEBOX_UPNEXT_HINT'), 545, 18, 0.6, 0.6, 0.6);
end;

procedure TScreenJukebox.OnHide;
begin
  ResultActive := false;
  NowPlayingClear;
  SoireeClearReactions;
  Singing.Close;
  SaveVocalsVolumeIfPending(true);
  ReviewShowTick := 0;
  SideButtonHover := -1;
  UpNextActive := false;
  FreeAndNil(Tex_Background);
  if fShowWebcam then
        begin
          Webcam.Release;
          fShowWebCam:=false;
        end;
  Background.OnFinish;
  //Display.SetCursor;
end;

function TScreenJukebox.FinishedMusic: boolean;
begin
    Result := AudioPlayback.Finished;

end;

procedure TScreenJukebox.AddRequestedSongs;
var
  Requests: TSongRequests;
  R, I: integer;
  Song: TSong;
begin
  Requests := SoireeTakeRequests;
  for R := 0 to High(Requests) do
  begin
    I := FindSongByListTitle(Requests[R].Artist, Requests[R].Title, true);
    if (I <> -1) then
    begin
      Song := CatSongs.Song[I];
      // only added if not in the list yet
      AddSongToJukeboxList(I);
      Log.LogStatus('Song requested from the evening page: ' + Song.Artist + ' - ' + SongListTitle(Song), 'Jukebox');
    end;
  end;
end;

function TScreenJukebox.HasNextSong: boolean;
var
  I: integer;
begin
  Result := false;
  if (Filter <> '') then
  begin
    // Finish ends the search: is there another song in the list without it?
    for I := 0 to High(JukeboxSongsList) do
      if (JukeboxSongsList[I] <> CurrentSongID) and
         FilterMatches(SongFilter, CatSongs.Song[JukeboxSongsList[I]]) then
        Exit(true);
  end
  else
    Result := (Length(JukeboxVisibleSongs) > 0) and
              (RepeatSongList or (CurrentSongList < High(JukeboxVisibleSongs)));
end;

// pause, play, next song and vocals volume sent by the remote control page
procedure TScreenJukebox.RunRemoteCommands;
var
  Commands: TRemoteCommands;
  I: integer;
begin
  Commands := SoireeTakeCommands;
  // too early (the list is not ready) or the jukebox is being left
  if (Length(Commands) = 0) or (not ShowFinish) or Assigned(Display.NextScreen) or
     (Length(JukeboxVisibleSongs) = 0) or (CurrentSong = nil) then
    Exit;

  for I := 0 to High(Commands) do
    case Commands[I].Action of
      raPause:
        if (not Paused) then
          Pause;
      raPlay:
        if Paused then
          Pause;
      raNext:
        // without a next song, Finish would leave the jukebox
        if HasNextSong then
          NextSong(true);
      raVocalsVolume:
        ChangeVocalsVolume(Commands[I].Value);
      raNotes:
        if (Ini.JukeboxNotes <> Commands[I].Value) then
          ToggleSinging(Ini.JukeboxNotes, 'JUKEBOX_SONGOPTIONS_NOTES');
      raScore:
        if (Ini.JukeboxScore <> Commands[I].Value) then
          ToggleSinging(Ini.JukeboxScore, 'JUKEBOX_SONGOPTIONS_SCORE');
      raSinger1:
        if (Ord(Singing.IsSingerOn(0)) <> Commands[I].Value) then
          SetSingerOn(0, Commands[I].Value = 1);
      raSinger2:
        if (Ord(Singing.IsSingerOn(1)) <> Commands[I].Value) then
          SetSingerOn(1, Commands[I].Value = 1);
      raScore1:
        if (Ord(Singing.IsScoreOn(0)) <> Commands[I].Value) then
          SetScoreOn(0, Commands[I].Value = 1);
      raScore2:
        if (Ord(Singing.IsScoreOn(1)) <> Commands[I].Value) then
          SetScoreOn(1, Commands[I].Value = 1);
    end;

  // the phone sees the new state at once
  WriteNowPlaying;
end;

procedure TScreenJukebox.WriteNowPlaying;
const
  MAX_UPCOMING = 30;
var
  State: TNowPlayingJukebox;
  I, Count: integer;
begin
  LastNowPlayingTick := SDL_GetTicks();
  AddRequestedSongs;
  if (CurrentSong = nil) then
    Exit;
  SetLength(State.Upcoming, 0);
  Count := 0;
  for I := CurrentSongList + 1 to High(JukeboxVisibleSongs) do
  begin
    if (Count >= MAX_UPCOMING) then
      Break;
    if (I < 0) then
      Continue;
    SetLength(State.Upcoming, Count + 1);
    State.Upcoming[Count] := CatSongs.Song[JukeboxVisibleSongs[I]];
    Inc(Count);
  end;
  State.Total := Length(JukeboxVisibleSongs);
  State.Paused := Paused;
  State.HasNext := HasNextSong;
  State.HasVocals := AudioPlayback.HasInstrumentalTrack;
  State.VocalsVolume := Ini.VocalsVolume;
  State.Notes := (Ini.JukeboxNotes = 1);
  State.Score := (Ini.JukeboxScore = 1);
  for I := 0 to High(State.SingerOn) do
  begin
    State.SingerOn[I] := Singing.IsSingerOn(I);
    State.ScoreOn[I] := Singing.IsScoreOn(I);
    State.SingerColor[I] := SingerColorName(I);
  end;
  // GetCurrentTime would start the song before the screen is shown
  State.Running := ShowFinish and (not Paused) and (not UpNextActive) and (not ResultActive);
  if (ShowFinish) then
    State.Position := Max(0, LyricsState.GetCurrentTime())
  else
    State.Position := 0;
  NowPlayingSetJukebox(CurrentSong, State);
end;

function TScreenJukebox.Draw: boolean;
var
  DisplayTime:  real;
  DisplayPrefix: string;
  DisplayMin:   integer;
  DisplaySec:   integer;
  CurLyricsTime: real;
  VideoFrameTime: Extended;
begin
  if (ScreenAct = 1) then
  begin
    // the search ends when the song list closes
    if (not SongListVisible) and (FindSongList or (Filter <> '')) then
      EndSongSearch;

    RunRemoteCommands;
  end;

  // keep en-cours.json (current song + upcoming songs) in step with the list
  if (SDL_GetTicks() - LastNowPlayingTick > 2000) then
    WriteNowPlaying;

  Renderer.ClearFrameBuffer(CLEAR_COLOR or CLEAR_DEPTH);
  Background.Draw;

  // draw background picture (if any, and if no visualizations)
  // when we don't check for visualizations the visualizations would
  // be overdrawn by the picture when {UNDEFINED UseTexture} in UVisualizer
  if (not fShowVisualization) or (fShowBackground) then
    SingDrawJukeboxBackground;

  if (fShowWebCam) then
    SingDrawWebCamFrame;


  // retrieve current lyrics time, we have to store the value to avoid
  // that min- and sec-values do not match
  CurLyricsTime := LyricsState.GetCurrentTime();

  // retrieve time for timebar text
  case (fTimebarMode) of
    tbmRemaining: begin
      DisplayTime := LyricsState.TotalTime - CurLyricsTime;
      DisplayPrefix := '-';
    end;
    tbmTotal: begin
      DisplayTime := LyricsState.TotalTime;
      DisplayPrefix := '#';
    end;
    else begin
      DisplayTime := CurLyricsTime;
      DisplayPrefix := '';
    end;
  end;

  DisplayMin := Round(DisplayTime) div 60;
  DisplaySec := Round(DisplayTime) mod 60;
  Text[JukeboxTextTimeText].Text := Format('%s%.2d:%.2d', [DisplayPrefix, DisplayMin, DisplaySec]);
  Text[JukeboxTextSongMenuTimeText].Text := Format('%s%.2d:%.2d', [DisplayPrefix, DisplayMin, DisplaySec]);

  // update and draw movie
  if Assigned(fCurrentVideo) and (not fShowWebcam) then
  begin
    // Just call this once
    // when Screens = 2
    if (ScreenAct = 1) then
    begin
      if (ShowFinish) then
      begin
        // everything is setup, determine the current position
        VideoFrameTime := CurrentSong.VideoGAP + LyricsState.GetCurrentTime();
      end
      else
      begin
        // Important: do not yet start the triggered timer by a call to
        // LyricsState.GetCurrentTime()
        VideoFrameTime := CurrentSong.VideoGAP;
      end;
      try
         fCurrentVideo.GetFrame(VideoFrameTime);
      except
      end;
    end;

    fCurrentVideo.AspectCorrection := acoLetterBox;
    fCurrentVideo.SetScreen(ScreenAct);
    fCurrentVideo.Draw;
    //DrawBlackBars();
  end;

  if (UpNextActive) then
  begin
    if (ScreenAct = 1) then
      UpdateUpNext;
  end;

  if (ResultActive) and (ScreenAct = 1) then
    UpdateResult;

  if (ResultActive) then
    Singing.DrawResult(ResultElapsed, 1 - ResultElapsed / RESULT_SHOW_TIME, Paused)
  else if (UpNextActive) then
    DrawUpNext
  else
  begin
    Singing.Draw(Lyrics, LyricsDuet);
    SingDrawJukebox;
  end;

  // check for music finish
  //Log.LogError('Check for music finish: ' + BoolToStr(Music.Finished) + ' ' + FloatToStr(LyricsState.CurrentTime*1000) + ' ' + IntToStr(CurrentSong.Finish));
  // a song that was never started (paused on jukebox start) reports its music as
  // finished: do not skip to the next song while paused
  if ShowFinish and (not Paused) and (not UpNextActive) and (not ResultActive) then
  begin
    if (not FinishedMusic) and
       ((CurrentSong.Finish = 0) or
        (LyricsState.GetCurrentTime() * 1000 <= CurrentSong.Finish)) then
    begin
      // analyze song if not paused
      if (not Paused) then
      begin
        SingJukebox(Self);
      end;
    end
    else
    begin
      if (not FadeOut) and (Screens=1) or (ScreenAct=2) then
      begin
        NextSong(false);
      end;
    end;
  end;

  if (ScreenAct = 1) and (SongListVisible) then
    DrawPlaylist;

  if (ScreenAct = 1) and (SongMenuVisible) then
    DrawSongMenu;

  if (ScreenAct = 1) and (ScreenJukeboxOptions.Visible) then
    ScreenJukeboxOptions.Draw;

  // draw time-bar
  if (ScreenAct = 1) and (ScreenJukebox.SongListVisible or ScreenJukebox.SongMenuVisible) then
    SingDrawJukeboxTimeBar();

  if (not UpNextActive) and (not ResultActive) then
    DrawSongInfo;

  if (ScreenAct = 1) then
  begin
    DrawVocalsVolume;
    Singing.DrawMessage;
    DrawReviewMark;
  end;
  SaveVocalsVolumeIfPending(false);

  // for move song
  if (Button[SongDescriptionClone].Visible) then
  begin
    LastTick := SDL_GetTicks();

    if (MoveSong) then
    begin
      DrawMoveLine();

      if (MoveDown) then
      begin
        if (SDL_GetTicks() - MouseDownList >= MAX_TIME_MOUSE_CHANGELIST) then
        begin
          MouseDownList := SDL_GetTicks();

          if (ListMin + 9 < High(JukeboxVisibleSongs)) then
          begin
            ListMin := ListMin + 1;
            ActualInteraction := ActualInteraction + 1;
          end;
        end;
      end;

      if (MoveUp) then
      begin
        if (SDL_GetTicks() - MouseUpList >= MAX_TIME_MOUSE_CHANGELIST) then
        begin
          MouseUpList := SDL_GetTicks();

          if (ListMin > 0) then
          begin
            ListMin := ListMin - 1;
            ActualInteraction := ActualInteraction - 1;
          end;
        end;
      end;

    end;

    Button[SongDescriptionClone].Draw();
  end;
  SoireeDrawReactions;

  if Paused = true then
     SDL_Delay(33);
  Result := true;
end;

procedure TScreenJukebox.NextSong(Skipped: boolean);
begin
  if (not ResultActive) and Singing.HasResult(Skipped) then
    StartResult
  else
    Finish;
end;

procedure TScreenJukebox.StartResult;
begin
  // the song may be skipped before its end
  if (not Paused) then
  begin
    LyricsState.Pause();
    AudioPlayback.Pause;
    if fCurrentVideo <> nil then
      fCurrentVideo.Pause;
  end;
  Paused := false;
  Button[JukeboxSongMenuPlayPause].SetSelect(Paused);
  Button[JukeboxPlayPause].SetSelect(Paused);

  ResultActive := true;
  ResultElapsed := 0;
  ResultLastTick := SDL_GetTicks();
end;

procedure TScreenJukebox.UpdateResult;
var
  Tick: cardinal;
begin
  Tick := SDL_GetTicks();
  // on hold, the score still has to reach its final value
  if (not Paused) or (ResultElapsed < JUKEBOX_RESULT_GROW_TIME) then
    ResultElapsed := ResultElapsed + (Tick - ResultLastTick);
  ResultLastTick := Tick;

  if (ResultElapsed >= RESULT_SHOW_TIME) and (not FadeOut) then
    Finish;
end;

procedure TScreenJukebox.Finish;
var
  I: integer;
begin
  ResultActive := false;
  UpNextActive := false;
  // the next song comes from the whole list, not from the found songs
  if (Filter <> '') then
    EndSongSearch;

  AudioPlayback.Stop;
  AudioPlayback.SetSyncSource(nil);

  Lyrics.UpperLineY := tmpLyricsUpperY;
  Lyrics.LowerLineY := tmpLyricsLowerY;

  LyricsState.Stop();
  LyricsState.SetSyncSource(nil);

  // close video files
  fVideoClip := nil;
  fCurrentVideo := nil;

  SetFontItalic(false);

  if (CurrentSongList = High(JukeboxVisibleSongs)) then
  begin
    if (RepeatSongList) then
    begin
      // resyart playlist
      if (RandomMode) then
      begin
        // new round: all songs may be played again, in another order
        for I := 0 to High(JukeboxVisibleSongs) do
          with CatSongs.Song[JukeboxVisibleSongs[I]] do
            EveningForget(ArtistASCII, TitleASCII);
        RandomList();
        // the song that just finished is at the top: start with the next one
        CurrentSongList := Min(CurrentSongList + 1, High(JukeboxVisibleSongs));
      end
      else
        CurrentSongList := 0;
      CatSongs.Selected := JukeboxVisibleSongs[CurrentSongList];
      PlayMusicAnnounced(CurrentSongList);
    end
    else
    begin
      FadeTo(@ScreenMain);
    end;
  end
  else
  begin
    CurrentSongList := CurrentSongList + 1;

    CatSongs.Selected := JukeboxVisibleSongs[CurrentSongList];

    PlayMusicAnnounced(CurrentSongList);
  end;
end;

 // Called on sentence change
 // SentenceIndex: index of the new active sentence
procedure TScreenJukebox.OnSentenceChange(SentenceIndex: cardinal);
begin
  // fill lyrics queue and set upper line to the current sentence
  while (Lyrics.GetUpperLineIndex() < SentenceIndex) or
    (not Lyrics.IsQueueFull) do
  begin
    // add the next line to the queue or a dummy if no more lines are available
    if (Lyrics.LineCounter <= High(CurrentSong.Tracks[0].Lines)) then
      Lyrics.AddLine(@CurrentSong.Tracks[0].Lines[Lyrics.LineCounter])
    else
      Lyrics.AddLine(nil);
  end;

end;

 // Called on sentence change of the part of singer 2 (duet mode only)
 // SentenceIndex: index of the new active sentence in track 2
procedure TScreenJukebox.OnSentenceChangeDuet(SentenceIndex: cardinal);
begin
  if (not DuetActive) then
    Exit;

  while (LyricsDuet.GetUpperLineIndex() < SentenceIndex) or
    (not LyricsDuet.IsQueueFull) do
  begin
    if (LyricsDuet.LineCounter <= High(CurrentSong.Tracks[1].Lines)) then
      LyricsDuet.AddLine(@CurrentSong.Tracks[1].Lines[LyricsDuet.LineCounter])
    else
      LyricsDuet.AddLine(nil);
  end;
end;

function TLyricsSyncSource.GetClock(): real;
begin
  Result := LyricsState.GetCurrentTime();
end;

function TMusicSyncSource.GetClock(): real;
begin
    Result := AudioPlayback.Position;
end;

procedure TScreenJukebox.AddSongToJukeboxList(ID: integer);
var
  I: integer;
  SongExist: boolean;
begin
  if (not CatSongs.Song[ID].Main) then
  begin
    SongExist := false;
    for I := 0 to High(JukeboxSongsList) do
    begin
      if (JukeboxSongsList[I] = ID) then
        SongExist := true;
    end;

    if (not SongExist) then
    begin
      SetLength(JukeboxSongsList, Length(JukeboxSongsList) + 1);
      JukeboxSongsList[High(JukeboxSongsList)] := ID;

      SetLength(JukeboxVisibleSongs, Length(JukeboxVisibleSongs) + 1);
      JukeboxVisibleSongs[High(JukeboxVisibleSongs)] := ID;
    end;
  end;
end;

procedure TScreenJukebox.ChangeVocalsVolumeByWheel(Delta: integer);
var
  NewVolume: integer;
begin
  // keep the volume on the 5 % steps of the options slide
  NewVolume := EnsureRange(Round(Ini.VocalsVolume / VOCALS_VOLUME_WHEEL_STEP) * VOCALS_VOLUME_WHEEL_STEP + Delta, 0, 100);
  ChangeVocalsVolume(NewVolume);
end;

procedure TScreenJukebox.ChangeVocalsVolume(NewVolume: integer);
begin
  if (NewVolume <> Ini.VocalsVolume) then
  begin
    SetVocalsVolumePercent(NewVolume);
    VocalsVolumeSavePending := true;
  end;
  VocalsVolumeWheelTick := SDL_GetTicks();
end;

procedure TScreenJukebox.SaveVocalsVolumeIfPending(Force: boolean);
begin
  // save once the wheel has stopped, not at every step
  if VocalsVolumeSavePending and
     (Force or (SDL_GetTicks() - VocalsVolumeWheelTick > VOCALS_VOLUME_SAVE_DELAY)) then
  begin
    VocalsVolumeSavePending := false;
    Ini.Save;
  end;
end;

procedure TScreenJukebox.DrawVocalsVolume;
const
  BoxW = 300;
  BoxH = 56;
  BarH = 8;
var
  Elapsed: cardinal;
  Alpha:   real;
  BoxX, BoxY: real;
  Caption: UTF8String;
begin
  if (VocalsVolumeWheelTick = 0) then
    Exit;

  Elapsed := SDL_GetTicks() - VocalsVolumeWheelTick;
  if (Elapsed >= VOCALS_VOLUME_SHOW_TIME + VOCALS_VOLUME_FADE_TIME) then
    Exit;

  if (Elapsed <= VOCALS_VOLUME_SHOW_TIME) then
    Alpha := 1
  else
    Alpha := 1 - (Elapsed - VOCALS_VOLUME_SHOW_TIME) / VOCALS_VOLUME_FADE_TIME;

  BoxX := (RenderW - BoxW) / 2;
  BoxY := 40;

  Renderer.Blend := true;
  Renderer.DrawQuad(BoxX, BoxY, 0, BoxW, BoxH, 0, 0, 0, 0.6 * Alpha);
  // volume bar
  Renderer.DrawQuad(BoxX + 15, BoxY + BoxH - BarH - 10, 0, BoxW - 30, BarH, 0.3, 0.3, 0.3, Alpha);
  Renderer.DrawQuad(BoxX + 15, BoxY + BoxH - BarH - 10, 0, (BoxW - 30) * Ini.VocalsVolume / 100, BarH, 1, 1, 1, Alpha);

  Caption := Language.Translate('JUKEBOX_SONGOPTIONS_VOCALS_VOLUME') + ' : ' + IntToStr(Ini.VocalsVolume) + ' %';
  SetFontFamily(0);
  SetFontStyle(ftBold);
  SetFontItalic(false);
  SetFontSize(24);
  SetFontColor(1, 1, 1, Alpha);
  SetFontPos(BoxX + (BoxW - TextWidth(Caption)) / 2, BoxY + 4);
  PrintText(Caption);
end;

procedure TScreenJukebox.MarkForReview;
var
  Tick: cardinal;
  Held: boolean;
begin
  // a key that is held (or hit twice) marks the passage only once
  Tick := SDL_GetTicks();
  Held := (ReviewKeyTick <> 0) and (Tick - ReviewKeyTick < REVIEW_KEY_DELAY);
  ReviewKeyTick := Tick;

  // during the announcement, the song has no passage to mark yet
  if Held or UpNextActive or (not ShowFinish) or (CurrentSong = nil) or
     (Length(JukeboxVisibleSongs) = 0) then
    Exit;

  ReviewSaved := MarkPassageForReview(CurrentSong, LyricsState.GetCurrentTime(), ReviewPassage);
  ReviewShowTick := Tick;
end;

// tells that the passage was marked
procedure TScreenJukebox.DrawReviewMark;
const
  BoxW = 620;
  BoxH = 66;
var
  Elapsed: cardinal;
  Alpha, BoxX, BoxY: real;
  Caption: UTF8String;

  procedure PrintLine(const Line: UTF8String; Y, Size: real);
  var
    Width: real;
  begin
    SetFontSize(Size);
    Width := TextWidth(Line);
    if (Width > BoxW - 30) then
    begin
      SetFontSize(Size * (BoxW - 30) / Width);
      Width := BoxW - 30;
    end;
    SetFontPos((RenderW - Width) / 2, Y);
    PrintText(Line);
  end;

begin
  if (ReviewShowTick = 0) then
    Exit;

  Elapsed := SDL_GetTicks() - ReviewShowTick;
  if (Elapsed >= REVIEW_SHOW_TIME + REVIEW_FADE_TIME) then
  begin
    ReviewShowTick := 0;
    Exit;
  end;

  if (Elapsed <= REVIEW_SHOW_TIME) then
    Alpha := 1
  else
    Alpha := 1 - (Elapsed - REVIEW_SHOW_TIME) / REVIEW_FADE_TIME;

  if ReviewSaved then
    Caption := Language.Translate('JUKEBOX_REVIEW_MARKED')
  else
    Caption := Language.Translate('JUKEBOX_REVIEW_FAILED');

  // below the box of the vocals volume
  BoxX := (RenderW - BoxW) / 2;
  BoxY := 104;

  Renderer.Blend := true;
  Renderer.DrawQuad(BoxX, BoxY, 0, BoxW, BoxH, 0, 0, 0, 0.7 * Alpha);

  SetFontFamily(0);
  SetFontStyle(ftBold);
  SetFontItalic(false);
  SetFontColor(1, 0.8, 0.2, Alpha);
  PrintLine(Caption, BoxY + 5, 26);
  SetFontColor(1, 1, 1, Alpha);
  PrintLine(ReviewPassage, BoxY + 36, 20);
end;

procedure TScreenJukebox.DrawSongInfo();
var
  I: integer;
  Alpha: real;
  CurrentTick: integer;
begin

  if (not(SongListVisible) and not(ScreenJukeboxOptions.Visible) and (ScreenAct = 1)) or (ScreenAct = 2) then
  begin
    CurrentTick := SDL_GetTicks() - LastTickChangeSong;

    if (CurrentTick < MAX_TIME_SONGDESC) then
      Alpha := 0
    else
      Alpha := (CurrentTick - MAX_TIME_SONGDESC)/MAX_TIME_FADESONGDESC;

    if (CurrentTick - MAX_TIME_SONGDESC < MAX_TIME_FADESONGDESC) then
    begin
      for I := 0 to High(Theme.Jukebox.StaticActualSongStatics) do
      begin
        Statics[JukeboxStaticActualSongStatic[I]].Texture.Alpha := 1 - Alpha;
        Statics[JukeboxStaticActualSongStatic[I]].Draw;
      end;

      Statics[JukeboxStaticActualSongCover].Texture.Alpha := 1 - Alpha;
      Statics[JukeboxStaticActualSongCover].Draw;

      Text[JukeboxTextActualSongArtist].Alpha := 1 - Alpha;
      Text[JukeboxTextActualSongArtist].Draw;

      Text[JukeboxTextActualSongTitle].Alpha := 1 - Alpha;
      Text[JukeboxTextActualSongTitle].Draw;
    end;
  end;

end;

procedure TScreenJukebox.PlayMusic(ID: integer; ShowList: boolean);
var
  Index:  integer;
  VideoFile, BgFile: IPath;
  success: boolean;
  Max: integer;
begin
  UpNextActive := false;
  ResultActive := false;
  Singing.SongUnloaded;

  // background texture (garbage disposal)
  FreeAndNil(Tex_Background);

  try
    if high(JukeboxVisibleSongs) < ID then
       ID:=0;
    if high(JukeboxVisibleSongs) < 0 then
       Finish;
    CurrentSong := CatSongs.Song[JukeboxVisibleSongs[ID]];
    WriteNowPlaying;
    Text[JukeboxTextActualSongArtist].Text := CurrentSong.Artist;
    Text[JukeboxTextActualSongTitle].Text := CurrentSong.Title;

  Button[JukeboxSongMenuPlaylist].SetSelect(false);
  Paused := false;

  // Cover
  RefreshCover;

  // reset video playback engine
  fVideoClip := nil;
  fCurrentVideo := nil;

  AspectCorrection := acoLetterBox;

  fTimebarMode := TTimebarMode(Ini.JukeboxTimebarMode);

  // a song loaded paused counts as played once the user starts it (see Pause)
  if (not StartPaused) then
    EveningMarkPlayed(CurrentSong.ArtistASCII, CurrentSong.TitleASCII);

  // FIXME: bad style, put the try-except into loadsong() and not here
  try
    success := CurrentSong.Analyse and CurrentSong.LoadSong(false);
  except
    success := false;
  end;

  if (not success) then
  begin
    // error loading song -> go back to previous screen and show some error message
    Display.AbortScreenChange;
    // select new song in party mode
    if (Length(CurrentSong.LastError) > 0) then
      ScreenPopupError.ShowPopup(Format(Language.Translate(CurrentSong.LastError), [CurrentSong.ErrorLineNo]))
    else
      ScreenPopupError.ShowPopup(Language.Translate('ERROR_CORRUPT_SONG'));
    // FIXME: do we need this?
    CurrentSong.Path := CatSongs.Song[CatSongs.Selected].Path;
    Exit;
  end;

  // open the instrumental track too (if the song has one),
  // so that the vocals volume can be changed like in the sing screen
  if (not Assigned(CurrentSong.Karaoke)) or (CurrentSong.Karaoke = PATH_NONE) then
    AudioPlayback.Open(CurrentSong.Path.Append(CurrentSong.Audio), nil)
  else
    AudioPlayback.Open(CurrentSong.Path.Append(CurrentSong.Audio), CurrentSong.Path.Append(CurrentSong.Karaoke));
  AudioPlayback.SetVolume(1.0);

  {*
   * == Background ==
   * We have four types of backgrounds:
   *   + Blank        : Nothing has been set, this is our fallback
   *   + Picture      : Picture has been set, and exists - otherwise we fallback
   *   + Video        : Video has been set, and exists - otherwise we fallback
   *   + Visualization: + Off        : No visualization
   *                    + WhenNoVideo: Overwrites blank and picture
   *                    + On         : Overwrites blank, picture and video
   *}

  {*
   * set background to: video
   *}
  fShowVisualization := false;

  VideoFile := CurrentSong.Path.Append(CurrentSong.Video);

  if (Ini.VideoEnabled = 1) and CurrentSong.Video.IsSet() and VideoFile.IsFile then
  begin
    fVideoClip := VideoPlayback.Open(VideoFile);
    fCurrentVideo := fVideoClip;
    if (fVideoClip <> nil) then
    begin
      fCurrentVideo.Position := CurrentSong.VideoGAP + CurrentSong.Start;
      //fCurrentVideo.Play;
    end;
  end;

  {*
   * set background to: picture
   *}
  //if (CurrentSong.Background.IsSet) and (fVideoClip = nil)
  //  and (TVisualizerOption(Ini.VisualizerOption) = voOff)  then
  if (CurrentSong.Background.IsSet) then
  begin
    BgFile := CurrentSong.Path.Append(CurrentSong.Background);
    try
      Tex_Background := Renderer.LoadTexture(BgFile);
    except
      Log.LogError('Background could not be loaded: ' + BgFile.ToNative);
      FreeAndNil(Tex_Background);
    end
  end
  else
  begin
    FreeAndNil(Tex_Background);
  end;

  {*
   * set background to: visualization (Overwrites all)
   *}
  //if (TVisualizerOption(Ini.VisualizerOption) in [voOn]) then
  if (not fShowWebcam) and (TVisualizerOption(Ini.VisualizerOption) in [voOn]) then
  begin
    fShowVisualization := true;
    fShowBackground := false;
    fCurrentVideo := Visualization.Open(PATH_NONE);
    if (fCurrentVideo <> nil) then
      fCurrentVideo.Play;
  end;

  {*
   * set background to: visualization (Videos are still shown)
   *}
  //if ((TVisualizerOption(Ini.VisualizerOption) in [voWhenNoVideo]) and
  //   (fVideoClip = nil)) then
  if (not fShowWebcam) and ((TVisualizerOption(Ini.VisualizerOption) in [voWhenNoVideo]) and
      (fVideoClip = nil)) then
  begin
    fShowVisualization := true;
    fShowBackground := false;
    fCurrentVideo := Visualization.Open(PATH_NONE);
    if (fCurrentVideo <> nil) then
      fCurrentVideo.Play;
  end;

  // load options
  LoadJukeboxSongOptions();

  // prepare lyrics timer
  LyricsState.Reset();

  LyricsState.SetCurrentTime(CurrentSong.Start);
  LyricsState.StartTime := CurrentSong.Gap;
  if (CurrentSong.Finish > 0) then
    LyricsState.TotalTime := CurrentSong.Finish / 1000
  else
  begin
    LyricsState.TotalTime := AudioPlayback.Length;
  end;

  LyricsState.UpdateBeats();

  // duet mode: show the parts of both singers
  DuetActive := (Ini.JukeboxDuet = 1) and CurrentSong.isDuet and
                (Length(CurrentSong.Tracks) > 1);
  UpdateLyricsSize;
  Singing.SongLoaded(DuetActive);

  // main text
  Lyrics.Clear(CurrentSong.BPM);

  // initialize lyrics by filling its queue
  while (not Lyrics.IsQueueFull) and
        (Lyrics.LineCounter <= High(CurrentSong.Tracks[0].Lines)) do
  begin
    Lyrics.AddLine(@CurrentSong.Tracks[0].Lines[Lyrics.LineCounter]);
  end;

  // duet mode: also prepare the lyrics of singer 2
  LyricsDuet.Clear(CurrentSong.BPM);
  if (DuetActive) then
  begin
    while (not LyricsDuet.IsQueueFull) and
          (LyricsDuet.LineCounter <= High(CurrentSong.Tracks[1].Lines)) do
    begin
      LyricsDuet.AddLine(@CurrentSong.Tracks[1].Lines[LyricsDuet.LineCounter]);
    end;
  end;

  Max := 9;

  if (High(JukeboxVisibleSongs) < 9) then
    Max := High(JukeboxVisibleSongs);

  for Index := 0 to 9 do
    Button[SongDescription[Index]].Selectable := false;

  for Index := 0 to Max do
  begin
    Button[SongDescription[Index]].Visible := true;
    Button[SongDescription[Index]].Selectable := true;
  end;

  Button[JukeboxFindSong].Visible := true;
  Button[JukeboxRepeatSongList].Visible := true;
  Button[JukeboxSongListOrder].Visible := true;
  Button[JukeboxRandomSongList].Visible := true;
  Button[JukeboxLyric].Visible := true;
  Button[JukeboxSongListUp].Visible := true;
  Button[JukeboxSongListDown].Visible := true;
  Button[JukeboxSongListClose].Visible := true;
  Button[JukeboxOptions].Visible := true;
  Button[JukeboxPlayPause].Visible := true;

  CurrentSongID := JukeboxVisibleSongs[CurrentSongList];

  PrepareNextRandomSong();

  if (not SongListVisibleFix) then
    SongListVisible := ShowList;

  Play();
  except
    ;
  end;
end;

procedure TScreenJukebox.RefreshCover();
var
  CoverPath: IPath;
begin

  CoverPath := CurrentSong.Path.Append(CurrentSong.Cover);

  Statics[StaticCover].Texture.Free;
  Statics[StaticCover].Texture := Renderer.GetTexture(CoverPath, TEXTURE_TYPE_PLAIN, 0);

  if (Statics[StaticCover].Texture = nil) then
    Statics[StaticCover].Texture := Renderer.GetTexture(Skin.GetTextureFileName('SongCover'), TEXTURE_TYPE_PLAIN, 0);

  Statics[StaticCover].Texture.X := Theme.Jukebox.SongCover.X;
  Statics[StaticCover].Texture.Y := Theme.Jukebox.SongCover.Y;
  Statics[StaticCover].Texture.W := Theme.Jukebox.SongCover.W;
  Statics[StaticCover].Texture.H := Theme.Jukebox.SongCover.H;
  Statics[StaticCover].Texture.Alpha := 0.7;

  Statics[JukeboxStaticActualSongCover].Texture.Free;
  Statics[JukeboxStaticActualSongCover].Texture := Statics[StaticCover].Texture.Clone;
  Statics[JukeboxStaticActualSongCover].Texture.X := Theme.Jukebox.StaticActualSongCover.X;
  Statics[JukeboxStaticActualSongCover].Texture.Y := Theme.Jukebox.StaticActualSongCover.Y;
  Statics[JukeboxStaticActualSongCover].Texture.W := Theme.Jukebox.StaticActualSongCover.W;
  Statics[JukeboxStaticActualSongCover].Texture.H := Theme.Jukebox.StaticActualSongCover.H;
  Statics[JukeboxStaticActualSongCover].Texture.Alpha := 1;
end;

const
  DUET_COLUMN_WIDTH = 50; // on the right of the song list
  DUET_BOX_SIZE     = 13;

// cuts the text of a song entry that would run into the duet column
procedure FitSongEntry(Entry: TButton);
var
  Line: UTF8String;
  MaxWidth: real;
begin
  MaxWidth := Entry.Texture.X + Entry.Texture.W - DUET_COLUMN_WIDTH - 5 - Entry.Text[0].X;
  Line := Entry.Text[0].Text;

  SetFontFamily(Entry.Text[0].Font);
  SetFontStyle(Entry.Text[0].Style);
  SetFontSize(Entry.Text[0].Size);
  SetFontItalic(false);
  if (TextWidth(Line) <= MaxWidth) then
    Exit;

  while (Line <> '') and (TextWidth(Line + '...') > MaxWidth) do
    Line := UTF8Copy(Line, 1, LengthUTF8(Line) - 1);
  Entry.Text[0].Text := TrimRight(Line) + '...';
end;

// title of the duet column, above the first song entry
procedure DrawDuetColumnTitle(Entry: TButton);
const
  TITLE_SIZE = 14;
var
  Caption: UTF8String;
begin
  Caption := Language.Translate('JUKEBOX_DUET_COLUMN');
  ResetFont;
  SetFontFamily(0);
  SetFontStyle(ftBold);
  SetFontItalic(false);
  SetFontSize(TITLE_SIZE);
  SetFontColor(1, 1, 1, 1);
  SetFontPos(Entry.Texture.X + Entry.Texture.W - (DUET_COLUMN_WIDTH + TextWidth(Caption)) / 2,
    Entry.Texture.Y - TITLE_SIZE - 1);
  PrintText(Caption);
end;

// check box of a song entry, checked for a duet
procedure DrawDuetBox(Entry: TButton; Checked: boolean);
var
  X, Y, Alpha: real;
begin
  X := Entry.Texture.X + Entry.Texture.W - (DUET_COLUMN_WIDTH + DUET_BOX_SIZE) / 2;
  Y := Entry.Texture.Y + (Entry.Texture.H - DUET_BOX_SIZE) / 2;
  if (Checked) then
    Alpha := 1
  else
    Alpha := 0.35;

  Renderer.Blend := true;
  Renderer.DrawBoundedBox(X, Y, X + DUET_BOX_SIZE, Y + DUET_BOX_SIZE, 0, 2, 1, 1, 1, Alpha);
  if (Checked) then
  begin
    Renderer.DrawLine(X + 2.5, Y + 6.5, X + 5.5, Y + 10, 0, 3, 1, 1, 1, 1);
    Renderer.DrawLine(X + 5.5, Y + 10, X + 10.5, Y + 3, 0, 3, 1, 1, 1, 1);
  end;
end;

procedure TScreenJukebox.DrawPlaylist;
var
  Report: string;
  I, J, Max: integer;
  SongDesc, Artist, Title, TimeString: UTF8String;
  CurrentTick: integer;
begin
  CurrentTick := SDL_GetTicks() - LastTick;

  if ((SongListVisibleFix) or (CurrentTick < MAX_TIME_PLAYLIST)) then
  begin
    SongMenuVisible := false;

    Statics[JukeboxStaticTimeBackground].Draw;
    Statics[JukeboxStaticTimeProgress].Draw;
    Statics[JukeboxStaticSongListBackground].Draw;

    Statics[StaticCover].Draw;

    Text[JukeboxTextTimeText].Draw;

    Button[JukeboxSongListUp].Draw;
    Button[JukeboxSongListDown].Draw;

    Max := 9;
    if (High(JukeboxVisibleSongs) < 9) then
      Max := High(JukeboxVisibleSongs);

    if (Max < 0) then
      ActualInteraction := -1;

    Text[JukeboxCountText].Text := IntToStr(ActualInteraction + 1) + '/' + IntToStr(length(JukeboxVisibleSongs));

    Text[JukeboxListText].Draw;
    Text[JukeboxCountText].Draw;

    Button[JukeboxFindSong].Draw;
    Button[JukeboxSongListOrder].Draw;
    Button[JukeboxRepeatSongList].Draw;
    Button[JukeboxRandomSongList].Draw;
    Button[JukeboxLyric].Draw;
    Button[JukeboxSongListClose].Draw;
    Button[JukeboxOptions].Draw;
    Button[JukeboxSongListFixPin].Draw;
    Button[JukeboxPlayPause].Draw;
    Button[JukeboxFilterDecade].Draw;
    Button[JukeboxFilterLanguage].Draw;
    Button[JukeboxFilterDuets].Draw;

    DrawDuetColumnTitle(Button[SongDescription[0]]);

    for I := 0 to 9 do
    begin
      try
        Button[SongDescription[I]].Visible := true;

        if (I <= Max) then
        begin
          Button[SongDescription[I]].Selectable := true;
          Artist := CatSongs.Song[JukeboxVisibleSongs[I + ListMin]].Artist;
          Title := CatSongs.Song[JukeboxVisibleSongs[I + ListMin]].Title;

          if (OrderType = 2) then
            SongDesc := Title + ' - ' + Artist
          else
            SongDesc := Artist + ' - ' + Title;
        end
        else
        begin
          Button[SongDescription[I]].Selectable := false;
          SongDesc := '';
          TimeString := '';
        end;

        if (Max > -1) then
        begin
          if (I <= Max) and (JukeboxVisibleSongs[I + ListMin] = CurrentSongID) and (not Button[SongDescription[I]].Selected) then
          begin
            Button[SongDescription[I]].Text[0].ColR := SelectColR;
            Button[SongDescription[I]].Text[0].ColG := SelectColG;
            Button[SongDescription[I]].Text[0].ColB := SelectColB;

            Button[SongDescription[I]].Text[1].ColR := SelectColR;
            Button[SongDescription[I]].Text[1].ColG := SelectColG;
            Button[SongDescription[I]].Text[1].ColB := SelectColB;
          end
          else
          begin
            Button[SongDescription[I]].Text[0].ColR := 1;
            Button[SongDescription[I]].Text[0].ColG := 1;
            Button[SongDescription[I]].Text[0].ColB := 1;

            Button[SongDescription[I]].Text[1].ColR := 1;
            Button[SongDescription[I]].Text[1].ColG := 1;
            Button[SongDescription[I]].Text[1].ColB := 1;
          end;
        end
        else
          Interaction := -1;

        Button[SongDescription[I]].Text[0].Text := SongDesc;
        Button[SongDescription[I]].Text[1].Text := TimeString;
        FitSongEntry(Button[SongDescription[I]]);
        Button[SongDescription[I]].Draw;
        if (I <= Max) then
          DrawDuetBox(Button[SongDescription[I]], CatSongs.Song[JukeboxVisibleSongs[I + ListMin]].isDuet);
      except
        on E : Exception do
        begin
          Report := 'Drawing of a jukebox entry failed. Check your theme files.' + LineEnding +
          'Stacktrace:' + LineEnding;
          if E <> nil then
          begin
	    Report := Report + 'Exception class: ' + E.ClassName + LineEnding +
	    'Message: ' + E.Message + LineEnding;
          end;
          Report := Report + BackTraceStrFunc(ExceptAddr);
          for J := 0 to ExceptFrameCount - 1 do
          begin
	    Report := Report + LineEnding + BackTraceStrFunc(ExceptFrames[J]);
          end;
          Log.LogWarn(Report, 'UScreenJukebox.DrawPlaylist');
        end;
      end;
    end;
  end
  else
    SongListVisible := false;

end;

procedure TScreenJukebox.DrawSongMenu;
var
  CurrentTick: integer;
begin
  CurrentTick := SDL_GetTicks() - LastSongMenuTick;

  if (CurrentTick < MAX_TIME_SONGMENU) then
  begin
    Statics[JukeboxStaticSongMenuTimeBackground].Draw;
    Statics[JukeboxStaticSongMenuTimeProgress].Draw;
    Statics[JukeboxStaticSongMenuBackground].Draw;

    Text[JukeboxTextSongMenuTimeText].Draw;

    Button[JukeboxSongMenuPlaylist].Draw;
    Button[JukeboxSongMenuOptions].Draw;
    Button[JukeboxSongMenuNext].Draw;
    Button[JukeboxSongMenuPrevious].Draw;
    Button[JukeboxSongMenuPlayPause].Draw;

    DrawSideButtons;
  end
  else
    SongMenuVisible := false;
end;

// the buttons of the singers are only useful with notes or score
function TScreenJukebox.SideButtonCount: integer;
begin
  if (Ini.JukeboxScore = 1) then
    Result := SIDE_BUTTON_COUNT
  else if (Singing.IsActive) then
    Result := SIDE_BUTTON_SINGER_SCORE
  else
    Result := SIDE_BUTTON_SINGER;
end;

procedure GetSideButtonPos(Index: integer; out X, Y, W: integer);
begin
  X := SIDE_BUTTON_X;
  W := SIDE_BUTTON_W;
  if (Index >= SIDE_BUTTON_SINGER_SCORE) then
  begin
    W := SIDE_BUTTON_SCORE_W;
    X := SIDE_BUTTON_X - (SIDE_BUTTON_STEP - SIDE_BUTTON_H) - W;
    Index := Index - SIDE_BUTTON_SINGER_SCORE + SIDE_BUTTON_SINGER;
  end;
  Y := SIDE_BUTTON_Y + Index * SIDE_BUTTON_STEP;
end;

// returns the side button at a position of the 800x600 raster, -1: none
function TScreenJukebox.SideButtonAt(X, Y: integer): integer;
var
  I, Left, Top, Width: integer;
begin
  Result := -1;
  for I := 0 to SideButtonCount - 1 do
  begin
    GetSideButtonPos(I, Left, Top, Width);
    if (X >= Left) and (X < Left + Width) and (Y >= Top) and (Y < Top + SIDE_BUTTON_H) then
      Exit(I);
  end;
end;

// does the same as the keys M, N, C, B, R, Shift+B and Shift+R
procedure TScreenJukebox.ClickSideButton(Index: integer);
begin
  case Index of
    SIDE_BUTTON_REVIEW: MarkForReview;
    SIDE_BUTTON_NOTES:  ToggleSinging(Ini.JukeboxNotes, 'JUKEBOX_SONGOPTIONS_NOTES');
    SIDE_BUTTON_SCORE:  ToggleSinging(Ini.JukeboxScore, 'JUKEBOX_SONGOPTIONS_SCORE');
    SIDE_BUTTON_SINGER..SIDE_BUTTON_SINGER_SCORE-1:
      SetSingerOn(Index - SIDE_BUTTON_SINGER, not Singing.IsSingerOn(Index - SIDE_BUTTON_SINGER));
    SIDE_BUTTON_SINGER_SCORE..SIDE_BUTTON_COUNT-1:
      SetScoreOn(Index - SIDE_BUTTON_SINGER_SCORE, not Singing.IsScoreOn(Index - SIDE_BUTTON_SINGER_SCORE));
  end;
end;

{ Mark the passage, notes, score and singers. The buttons of the options that are
  on are light (or have the color of the singer), the letter of the shortcut key
  is bold and underlined. }
procedure TScreenJukebox.DrawSideButtons;
var
  I, KeyPos, Singer, X, Y, W: integer;
  Size, Back, Ink, TextX, TextY, KeyX, KeyW: real;
  Caption: UTF8String;
  Active: boolean;
  Col: TRGB;

  // prints a part of the caption at TextX and returns its width
  function PrintPart(const Part: UTF8String; Style: integer): real;
  begin
    Result := 0;
    if (Part = '') then
      Exit;
    SetFontStyle(Style);
    // each style has its own size and color
    SetFontSize(Size);
    SetFontColor(Ink, Ink, Ink, 1);
    Result := TextWidth(Part);
    SetFontPos(TextX, TextY);
    PrintText(Part);
    TextX := TextX + Result;
  end;

begin
  Renderer.Blend := true;
  ResetFont;
  SetFontFamily(0);
  SetFontItalic(false);

  for I := 0 to SideButtonCount - 1 do
  begin
    GetSideButtonPos(I, X, Y, W);
    Size := 24;
    Singer := -1;
    if (I >= SIDE_BUTTON_SINGER_SCORE) then
    begin
      Singer := I - SIDE_BUTTON_SINGER_SCORE;
      Active := Singing.IsScoreOn(Singer);
      Caption := Language.Translate('JUKEBOX_BUTTON_SINGER_SCORE');
      Size := 20;
    end
    else if (I >= SIDE_BUTTON_SINGER) then
    begin
      Singer := I - SIDE_BUTTON_SINGER;
      Active := Singing.IsSingerOn(Singer);
      Caption := SingerColorName(Singer);
    end
    else
    begin
      Active := ((I = SIDE_BUTTON_NOTES) and (Ini.JukeboxNotes = 1)) or
                ((I = SIDE_BUTTON_SCORE) and (Ini.JukeboxScore = 1));
      Caption := Language.Translate(SIDE_BUTTON_CAPTION[I]);
    end;

    if (Active) then
    begin
      Back := 0.9;
      Ink := 0;
      if (Singer >= 0) then
      begin
        Col := GetPlayerColor(Ini.PlayerColor[Singer]);
        // black or white text, depending on what is readable on the color
        if (0.3 * Col.R + 0.59 * Col.G + 0.11 * Col.B <= 0.4) then
          Ink := 1;
      end;
    end
    else
    begin
      Back := 0.1;
      Ink := 1;
    end;
    if (not Active) or (Singer < 0) then
    begin
      Col.R := Back;
      Col.G := Back;
      Col.B := Back;
    end;
    if (SideButtonHover = I) then
    begin
      Col.R := Col.R + (0.5 - Col.R) * 0.4;
      Col.G := Col.G + (0.5 - Col.G) * 0.4;
      Col.B := Col.B + (0.5 - Col.B) * 0.4;
    end;

    // light frame, so that the button is visible on every video
    Renderer.DrawQuad(X - 1, Y - 1, 0, W + 2, SIDE_BUTTON_H + 2, 0.7, 0.7, 0.7, 0.8);
    Renderer.DrawQuad(X, Y, 0, W, SIDE_BUTTON_H, Col.R, Col.G, Col.B, 1);

    KeyPos := Pos(SIDE_BUTTON_KEY[I], LowerCase(Caption));
    if (KeyPos = 0) then
      KeyPos := Length(Caption) + 1; // translation without the letter

    // center the caption
    SetFontStyle(ftRegular);
    SetFontSize(Size);
    TextX := TextWidth(Copy(Caption, 1, KeyPos - 1)) + TextWidth(Copy(Caption, KeyPos + 1, MaxInt));
    SetFontStyle(ftBold);
    SetFontSize(Size);
    TextX := TextX + TextWidth(Copy(Caption, KeyPos, 1));
    TextX := X + (W - TextX) / 2;
    TextY := Y + 1 + (24 - Size) / 2;

    PrintPart(Copy(Caption, 1, KeyPos - 1), ftRegular);
    KeyX := TextX;
    KeyW := PrintPart(Copy(Caption, KeyPos, 1), ftBold);
    PrintPart(Copy(Caption, KeyPos + 1, MaxInt), ftRegular);

    if (KeyW > 0) then
      Renderer.DrawQuad(KeyX, Y + SIDE_BUTTON_H - 6, 0, KeyW, 2, Ink, Ink, Ink, 1);
  end;

  SetFontStyle(ftRegular);
end;

procedure TScreenJukebox.LoadJukeboxSongOptions();
var
  Opts: TSongOptions;
begin

  Opts := DataBase.GetSongOptions(CurrentSong);

  if (Opts = nil) then
  begin
    ScreenJukeboxOptions.LoadDefaultOptions;
  end
  else
  begin

    if (Opts.LyricSingFillColor = '') then
    begin
      ScreenJukeboxOptions.LoadDefaultOptions;
      Exit;
    end;

    ScreenJukeboxOptions.LoadSongOptions(Opts);
  end;
end;

end.
