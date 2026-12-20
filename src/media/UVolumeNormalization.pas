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

unit UVolumeNormalization;

{*
 * Automatic volume normalization of songs.
 *
 * The loudness of the audio file of a song is measured once (integrated
 * loudness as defined by ITU-R BS.1770 / EBU R128, with K-weighting and
 * gating) in a background thread, and stored in a small cache file next
 * to the config, so that every song plays back at about the same loudness.
 * The song files themselves are never modified.
 *
 * The gain is computed from the main audio file (#MP3/#AUDIO) and applied
 * to it and to the instrumental track (#INSTRUMENTAL) alike, so the
 * vocals/instrumental balance of the song is kept.
 *}

interface

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

{$I switches.inc}

uses
  UPath;

{**
 * Returns true and the gain (linear factor) to apply if the loudness of
 * the file is already known.
 *}
function VolumeNormalizationLookup(const Filename: IPath; out Gain: single): boolean;

{**
 * Asks for the loudness of the file to be measured in the background.
 * When done, AudioPlayback.ApplyVolumeNormalization() is called in the
 * main thread. A newer request replaces an older one that is still waiting
 * or running.
 *}
procedure VolumeNormalizationRequest(const Filename: IPath);

{**
 * Stops the background thread. Call it before the audio decoders are
 * finalized.
 *}
procedure VolumeNormalizationFinalize;

implementation

uses
  Classes,
  SysUtils,
  Math,
  UMain,
  UMusic,
  UPlatform,
  ULog;

const
  // loudness all songs are brought to (in LUFS)
  TARGET_LOUDNESS = -16.0;
  // limits of the gain (in dB)
  MAX_BOOST_DB = 12.0;
  MAX_CUT_DB = -24.0;
  // loudness below this is considered silence (ITU-R BS.1770 absolute gate)
  ABSOLUTE_GATE = -70.0;
  CACHE_FILENAME = 'volume_normalization.cache';
  CACHE_VERSION_LINE = '# USDX volume normalization cache v1';

type
  TLoudnessEntry = class
    Age: integer;
    Loudness: double;
    Peak: double;
  end;

  TAnalysisThread = class(TThread)
  protected
    procedure Execute; override;
  end;

  PAnalysisResult = ^TAnalysisResult;
  TAnalysisResult = record
    Filename: UTF8String;
  end;

var
  Lock: TRTLCriticalSection;
  Cache: TStringList = nil;
  CacheFile: IPath = nil;
  PendingName: UTF8String = '';
  PendingAge: integer = 0;
  CurrentName: UTF8String = '';
  AbortRequested: boolean = false;
  WakeEvent: PRTLEvent = nil;
  Worker: TAnalysisThread = nil;
  Finalized: boolean = false;

{ Cache }

function ParseFloat(const S: string; out Value: double): boolean;
var
  FS: TFormatSettings;
begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  Result := TryStrToFloat(S, Value, FS);
end;

function FormatValue(Value: double): string;
var
  FS: TFormatSettings;
begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  Result := FormatFloat('0.0000', Value, FS);
end;

// adds or replaces an entry, Lock must be held
procedure SetEntry(const Name: UTF8String; Age: integer; Loudness, Peak: double);
var
  Index: integer;
  Entry: TLoudnessEntry;
begin
  if Cache.Find(Name, Index) then
    Entry := TLoudnessEntry(Cache.Objects[Index])
  else
  begin
    Entry := TLoudnessEntry.Create;
    Cache.AddObject(Name, Entry);
  end;
  Entry.Age := Age;
  Entry.Loudness := Loudness;
  Entry.Peak := Peak;
end;

// Lock must be held
procedure LoadCache;
var
  Stream: TBinaryFileStream;
  Content: AnsiString;
  Lines, Fields: TStringList;
  I: integer;
  Age: integer;
  Loudness, Peak: double;
begin
  if Assigned(Cache) then
    Exit;

  Cache := TStringList.Create;
  Cache.Sorted := true;
  Cache.Duplicates := dupIgnore;
  Cache.CaseSensitive := false;
  Cache.OwnsObjects := true;

  CacheFile := Platform.GetGameUserPath.Append(CACHE_FILENAME);
  if not CacheFile.IsFile then
    Exit;

  Lines := TStringList.Create;
  Fields := TStringList.Create;
  try
    try
      Stream := TBinaryFileStream.Create(CacheFile, fmOpenRead or fmShareDenyWrite);
      try
        SetLength(Content, Stream.Size);
        if System.Length(Content) > 0 then
          Stream.ReadBuffer(Content[1], System.Length(Content));
      finally
        Stream.Free;
      end;
    except
      Log.LogWarn('Could not read ' + CacheFile.ToNative, 'VolumeNormalization');
      Exit;
    end;

    Lines.Text := Content;
    Fields.Delimiter := #9;
    Fields.StrictDelimiter := true;
    // one line per file: age <tab> loudness <tab> peak <tab> path
    // (later lines replace earlier ones for the same path)
    for I := 0 to Lines.Count - 1 do
    begin
      if (System.Length(Lines[I]) = 0) or (Lines[I][1] = '#') then
        Continue;
      Fields.DelimitedText := Lines[I];
      if (Fields.Count = 4) and TryStrToInt(Fields[0], Age) and
         ParseFloat(Fields[1], Loudness) and ParseFloat(Fields[2], Peak) then
        SetEntry(Fields[3], Age, Loudness, Peak);
    end;
  finally
    Fields.Free;
    Lines.Free;
  end;
end;

// appends an entry to the cache file, Lock must be held
procedure AppendToCacheFile(const Name: UTF8String; Age: integer; Loudness, Peak: double);
var
  Stream: TBinaryFileStream;
  Line: AnsiString;
begin
  try
    if CacheFile.IsFile then
    begin
      Stream := TBinaryFileStream.Create(CacheFile, fmOpenReadWrite or fmShareDenyWrite);
      Stream.Seek(0, soEnd);
      Line := '';
    end
    else
    begin
      Stream := TBinaryFileStream.Create(CacheFile, fmCreate);
      Line := CACHE_VERSION_LINE + LineEnding;
    end;
    try
      Line := Line + IntToStr(Age) + #9 + FormatValue(Loudness) + #9 +
              FormatValue(Peak) + #9 + Name + LineEnding;
      Stream.WriteBuffer(Line[1], System.Length(Line));
    finally
      Stream.Free;
    end;
  except
    // the cache only saves time, playback works without it
  end;
end;

function GainFromLoudness(Loudness, Peak: double): single;
var
  GainDb: double;
begin
  GainDb := TARGET_LOUDNESS - Loudness;
  // never push the peaks over full scale (would distort)
  if (Peak > 0) and (GainDb > -20 * Log10(Peak)) then
    GainDb := Max(0, -20 * Log10(Peak));
  GainDb := EnsureRange(GainDb, MAX_CUT_DB, MAX_BOOST_DB);
  Result := Power(10, GainDb / 20);
end;

function VolumeNormalizationLookup(const Filename: IPath; out Gain: single): boolean;
var
  Index: integer;
  Entry: TLoudnessEntry;
begin
  Result := false;
  Gain := 1.0;
  if Finalized then
    Exit;

  EnterCriticalSection(Lock);
  try
    LoadCache;
    if Cache.Find(Filename.ToUTF8, Index) then
    begin
      Entry := TLoudnessEntry(Cache.Objects[Index]);
      if Entry.Age = Filename.GetFileAge then
      begin
        Gain := GainFromLoudness(Entry.Loudness, Entry.Peak);
        Result := true;
      end;
    end;
  finally
    LeaveCriticalSection(Lock);
  end;
end;

{ Loudness measurement (ITU-R BS.1770-4) }

type
  TBiquad = record
    B0, B1, B2, A1, A2: double;
  end;

  TFilterState = record
    Z1, Z2, Z3, Z4: double; // two stages, direct form II transposed
  end;

procedure GetKWeightingFilters(SampleRate: double; out Shelf, HighPass: TBiquad);
var
  F0, G, Q, K, Vh, Vb, A0: double;
begin
  // stage 1: high shelf (head effects)
  F0 := 1681.974450955533;
  G  := 3.999843853973347;
  Q  := 0.7071752369554196;
  K  := Tan(Pi * F0 / SampleRate);
  Vh := Power(10, G / 20);
  Vb := Power(Vh, 0.4996667741545416);
  A0 := 1 + K / Q + K * K;
  Shelf.B0 := (Vh + Vb * K / Q + K * K) / A0;
  Shelf.B1 := 2 * (K * K - Vh) / A0;
  Shelf.B2 := (Vh - Vb * K / Q + K * K) / A0;
  Shelf.A1 := 2 * (K * K - 1) / A0;
  Shelf.A2 := (1 - K / Q + K * K) / A0;

  // stage 2: high pass (RLB weighting)
  F0 := 38.13547087602444;
  Q  := 0.5003270373238773;
  K  := Tan(Pi * F0 / SampleRate);
  A0 := 1 + K / Q + K * K;
  HighPass.B0 := 1;
  HighPass.B1 := -2;
  HighPass.B2 := 1;
  HighPass.A1 := 2 * (K * K - 1) / A0;
  HighPass.A2 := (1 - K / Q + K * K) / A0;
end;

function OpenDecoder(const Filename: IPath): TAudioDecodeStream;
var
  I: integer;
begin
  Result := nil;
  for I := 0 to AudioDecoders.Count - 1 do
  begin
    Result := IAudioDecoder(AudioDecoders[I]).Open(Filename);
    if Assigned(Result) then
      Exit;
  end;
end;

function AnalyzeFile(Thread: TThread; const Filename: IPath; out Loudness, Peak: double): boolean;
const
  BUFFER_FRAMES = 8192;
var
  Stream: TAudioDecodeStream;
  Info: TAudioFormatInfo;
  SampleFormat: TAudioSampleFormat;
  Channels, FrameSize, SampleSize: integer;
  SegmentFrames, FramesInSegment: integer;
  Buffer: array of byte;
  BytesRead, FrameCount, F, C: integer;
  Shelf, HighPass: TBiquad;
  States: array of TFilterState;
  Sample, Y, SegmentSum: double;
  P: PByte;
  Segments: array of double;
  SegmentCount: integer;
  Blocks: array of double;
  BlockCount, I: integer;
  Sum, Threshold: double;
  N: integer;

  procedure AddSegment(Value: double);
  begin
    if SegmentCount >= System.Length(Segments) then
      SetLength(Segments, System.Length(Segments) * 2 + 1024);
    Segments[SegmentCount] := Value;
    Inc(SegmentCount);
  end;

  function BlockLoudness(Energy: double): double;
  begin
    if Energy <= 0 then
      Result := -1000
    else
      Result := -0.691 + 10 * Log10(Energy);
  end;

begin
  Result := false;
  Loudness := 0;
  Peak := 0;

  Stream := OpenDecoder(Filename);
  if not Assigned(Stream) then
    Exit;

  try
    Info := Stream.GetAudioFormatInfo;
    SampleFormat := Info.Format;
    if not (SampleFormat in [asfU8, asfS16, asfS32, asfFloat, asfDouble]) then
      Exit;
    Channels := Info.Channels;
    FrameSize := Info.FrameSize;
    SampleSize := AudioSampleSize[SampleFormat];
    if (Channels <= 0) or (FrameSize <= 0) or (Info.SampleRate < 8000) then
      Exit;

    GetKWeightingFilters(Info.SampleRate, Shelf, HighPass);
    SetLength(States, Channels);
    FillChar(States[0], SizeOf(TFilterState) * Channels, 0);

    // 100 ms segments, a 400 ms gating block is made of 4 segments
    SegmentFrames := Round(Info.SampleRate / 10);
    FramesInSegment := 0;
    SegmentSum := 0;
    SegmentCount := 0;

    SetLength(Buffer, BUFFER_FRAMES * FrameSize);
    while true do
    begin
      if Thread.CheckTerminated or AbortRequested then
        Exit;

      BytesRead := Stream.ReadData(@Buffer[0], System.Length(Buffer));
      if BytesRead <= 0 then
        Break;

      FrameCount := BytesRead div FrameSize;
      P := @Buffer[0];
      for F := 0 to FrameCount - 1 do
      begin
        for C := 0 to Channels - 1 do
        begin
          case SampleFormat of
            asfU8:     Sample := (PByte(P)^ - 128) / 128;
            asfS16:    Sample := PSmallInt(P)^ / 32768;
            asfS32:    Sample := PLongInt(P)^ / 2147483648.0;
            asfFloat:  Sample := PSingle(P)^;
            else       Sample := PDouble(P)^;
          end;
          Inc(P, SampleSize);

          if Abs(Sample) > Peak then
            Peak := Abs(Sample);

          with States[C] do
          begin
            Y := Shelf.B0 * Sample + Z1;
            Z1 := Shelf.B1 * Sample - Shelf.A1 * Y + Z2;
            Z2 := Shelf.B2 * Sample - Shelf.A2 * Y;
            Sample := Y;
            Y := HighPass.B0 * Sample + Z3;
            Z3 := HighPass.B1 * Sample - HighPass.A1 * Y + Z4;
            Z4 := HighPass.B2 * Sample - HighPass.A2 * Y;
          end;
          SegmentSum := SegmentSum + Y * Y;
        end;

        Inc(FramesInSegment);
        if FramesInSegment >= SegmentFrames then
        begin
          AddSegment(SegmentSum / SegmentFrames);
          SegmentSum := 0;
          FramesInSegment := 0;
        end;
      end;

      if Stream.EOF then
        Break;
    end;

    if (FramesInSegment > 0) and (SegmentCount < 4) then
      AddSegment(SegmentSum / FramesInSegment);
    if SegmentCount = 0 then
      Exit;

    // gating blocks of 400 ms with 75% overlap
    if SegmentCount < 4 then
    begin
      BlockCount := 1;
      SetLength(Blocks, 1);
      Sum := 0;
      for I := 0 to SegmentCount - 1 do
        Sum := Sum + Segments[I];
      Blocks[0] := Sum / SegmentCount;
    end
    else
    begin
      BlockCount := SegmentCount - 3;
      SetLength(Blocks, BlockCount);
      for I := 0 to BlockCount - 1 do
        Blocks[I] := (Segments[I] + Segments[I + 1] + Segments[I + 2] + Segments[I + 3]) / 4;
    end;

    // absolute gate
    Sum := 0;
    N := 0;
    for I := 0 to BlockCount - 1 do
      if BlockLoudness(Blocks[I]) > ABSOLUTE_GATE then
      begin
        Sum := Sum + Blocks[I];
        Inc(N);
      end;
    if N = 0 then
      Exit; // silence

    // relative gate (10 LU below the absolute-gated loudness)
    Threshold := BlockLoudness(Sum / N) - 10;
    Sum := 0;
    N := 0;
    for I := 0 to BlockCount - 1 do
      if (BlockLoudness(Blocks[I]) > ABSOLUTE_GATE) and
         (BlockLoudness(Blocks[I]) > Threshold) then
      begin
        Sum := Sum + Blocks[I];
        Inc(N);
      end;
    if N = 0 then
      Exit;

    Loudness := BlockLoudness(Sum / N);
    Result := true;
  finally
    Stream.Free;
  end;
end;

{ Background thread }

procedure ApplyResultInMainThread(Data: Pointer);
var
  AnalysisResult: PAnalysisResult;
  Filename: IPath;
  Gain: single;
begin
  AnalysisResult := PAnalysisResult(Data);
  try
    Filename := Path(AnalysisResult^.Filename);
    if VolumeNormalizationLookup(Filename, Gain) then
    begin
      Log.LogInfo('Volume normalization: ' + FormatFloat('0.0', 20 * Log10(Gain)) +
                  ' dB for "' + Filename.ToNative + '"', 'VolumeNormalization');
      if Assigned(AudioPlayback()) then
        AudioPlayback.ApplyVolumeNormalization(Filename, Gain);
    end;
  finally
    Dispose(AnalysisResult);
  end;
end;

procedure TAnalysisThread.Execute;
var
  Name: UTF8String;
  Age: integer;
  Loudness, Peak: double;
  AnalysisResult: PAnalysisResult;
begin
  while not Terminated do
  begin
    RTLEventWaitFor(WakeEvent, 1000);
    if Terminated then
      Break;

    EnterCriticalSection(Lock);
    try
      Name := PendingName;
      Age := PendingAge;
      PendingName := '';
      CurrentName := Name;
      AbortRequested := false;
    finally
      LeaveCriticalSection(Lock);
    end;

    if Name = '' then
      Continue;

    try
      if AnalyzeFile(Self, Path(Name), Loudness, Peak) then
      begin
        EnterCriticalSection(Lock);
        try
          SetEntry(Name, Age, Loudness, Peak);
          AppendToCacheFile(Name, Age, Loudness, Peak);
        finally
          LeaveCriticalSection(Lock);
        end;

        if not Terminated then
        begin
          New(AnalysisResult);
          AnalysisResult^.Filename := Name;
          MainThreadExec(@ApplyResultInMainThread, AnalysisResult);
        end;
      end;
    except
      // a broken file must not stop the thread
    end;

    EnterCriticalSection(Lock);
    CurrentName := '';
    LeaveCriticalSection(Lock);
  end;
end;

procedure VolumeNormalizationRequest(const Filename: IPath);
var
  Name: UTF8String;
begin
  if Finalized then
    Exit;

  Name := Filename.ToUTF8;
  EnterCriticalSection(Lock);
  try
    LoadCache;
    // already being measured: nothing to do
    if (CurrentName <> '') and SameText(CurrentName, Name) then
    begin
      PendingName := '';
      Exit;
    end;
    PendingName := Name;
    PendingAge := Filename.GetFileAge;
    // the song that was being measured is not wanted anymore
    if CurrentName <> '' then
      AbortRequested := true;
  finally
    LeaveCriticalSection(Lock);
  end;

  if not Assigned(Worker) then
  begin
    Worker := TAnalysisThread.Create(true);
    Worker.Priority := tpLower;
    Worker.FreeOnTerminate := false;
    Worker.Start;
  end;
  RTLEventSetEvent(WakeEvent);
end;

procedure VolumeNormalizationFinalize;
begin
  if Finalized then
    Exit;
  Finalized := true;
  if Assigned(Worker) then
  begin
    Worker.Terminate;
    RTLEventSetEvent(WakeEvent);
    Worker.WaitFor;
    FreeAndNil(Worker);
  end;
end;

initialization
  InitCriticalSection(Lock);
  WakeEvent := RTLEventCreate;

finalization
  VolumeNormalizationFinalize;
  RTLEventDestroy(WakeEvent);
  FreeAndNil(Cache);
  DoneCriticalSection(Lock);

end.
