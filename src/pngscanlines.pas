unit PNGScanlines;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, FPImage;

function ReadPNGScanlines(Source:TStream; Image:TFPCustomImage):Boolean;

implementation
uses SysUtils, Math, PNGComn, ZStream, PasZLib;

type
  { Present consecutive image chunks as one compressed stream. }
  TPNGData=class(TStream)
    Source:TStream;
    Remaining,Checksum:Cardinal;
    Limit:Int64;
    Finished:Boolean;
    function NextChunk:Boolean;
    function Read(var Buffer; Count:LongInt):LongInt; override;
  end;

function TPNGData.NextChunk:Boolean;
var Kind:TChunkCode;
begin
  Remaining:=BEtoN(Source.ReadDWord);
  Source.ReadBuffer(Kind,4);
  if (Remaining>MaxChunkLength) or (Int64(Remaining)+4>Limit-Source.Position) then
    raise EReadError.Create('Incomplete PNG chunk');
  Result:=Kind='IDAT';
  if Result then Checksum:=crc32(0,@Kind,4)
  else if (Kind='tRNS') or (Kind='IEND') or ((Kind[0] in ['A'..'Z']) and (Kind<>'PLTE')) then Finished:=True;
end;

function TPNGData.Read(var Buffer; Count:LongInt):LongInt;
begin
  Result:=0; if Count<=0 then Exit;
  while not Finished do begin
    if Remaining>0 then begin
      Result:=Min(Count,LongInt(Remaining));
      Source.ReadBuffer(Buffer,Result);
      Checksum:=crc32(Checksum,@Buffer,Result);
      Dec(Remaining,Result);
    end;
    if Remaining=0 then begin
      if BEtoN(Source.ReadDWord)<>Checksum then raise EReadError.Create('Invalid PNG checksum');
      Finished:=not NextChunk;
    end;
    if Result>0 then Exit;
  end;
end;

procedure Unfilter(Kind:Byte; const Previous:TBytes; var Row:TBytes; Step:Integer);
var I,L,U,D,DL,DU,DD:Integer;
begin
  case Kind of
    0:Exit;
    1:for I:=Step to High(Row) do Row[I]:=(Row[I]+Row[I-Step]) and 255;
    2:for I:=Step to High(Row) do Row[I]:=(Row[I]+Previous[I]) and 255;
    3:for I:=Step to High(Row) do Row[I]:=(Row[I]+(Row[I-Step]+Previous[I]) div 2) and 255;
    4:for I:=Step to High(Row) do begin
      L:=Row[I-Step]; U:=Previous[I]; D:=Previous[I-Step];
      DL:=Abs(U-D); DU:=Abs(L-D); DD:=Abs(L+U-D-D);
      if (DL<=DU) and (DL<=DD) then D:=L else if DU<=DD then D:=U;
      Row[I]:=(Row[I]+D) and 255;
    end;
    else raise EReadError.Create('Invalid PNG filter');
  end;
end;

function ReadPNGScanlines(Source:TStream; Image:TFPCustomImage):Boolean;
var Header:packed record
      Magic:array[0..7] of Byte;
      Length:Cardinal;
      Tag:TChunkCode;
      Width,Height:Cardinal;
      Depth,ColorType,Compression,Filter,Interlace:Byte;
      Checksum:Cardinal;
    end;
    Kind:Byte; W,H,Channels,Stride,Step,X,Y,I:Integer;
    Data:TPNGData; Inflate:TDecompressionStream; Lines:array[0..1] of TBytes;
    Row:TBytes; Color:TFPColor;
  function Channel(Offset:Integer):Word; inline;
  begin
    if Stride=1 then Result:=Row[Offset]*257
    else Result:=Row[Offset]*256+Row[Offset+1];
  end;
begin
  { Stream grayscale and truecolor images using two scanlines. The general reader
    handles palettes, interlacing, transparency keys and packed samples. }
  Result:=False;
  if Source.Read(Header,SizeOf(Header))<>SizeOf(Header) then Exit;
  with Header do begin
    if not CompareMem(@Magic,@Signature,8) or (BEtoN(Length)<>13) or (Tag<>'IHDR') or
       not (Depth in [8,16]) or not (ColorType in [0,2,4,6]) or (Compression or Filter or Interlace<>0) or
       (BEtoN(Checksum)<>crc32(0,@Tag,17)) then Exit;
    W:=BEtoN(Width); H:=BEtoN(Height);
    Stride:=Depth div 8; Channels:=1+2*Ord(ColorType in [2,6])+Ord(ColorType in [4,6]);
    Step:=Stride*Channels;
  end;
  Data:=TPNGData.Create;
  try
    Data.Source:=Source; Data.Limit:=Source.Size;
    while not Data.NextChunk do begin
      if Data.Finished then Exit;
      Source.Seek(Data.Remaining+4,soCurrent);
    end;
    Image.SetSize(W,H);
    SetLength(Lines[0],(W+1)*Step); SetLength(Lines[1],(W+1)*Step);
    Inflate:=TDecompressionStream.Create(Data);
    try
      Color.Alpha:=65535;
      for Y:=0 to H-1 do begin
        Row:=Lines[Y and 1];
        Kind:=Inflate.ReadByte;
        Inflate.ReadBuffer(Row[Step],W*Step);
        Unfilter(Kind,Lines[1-(Y and 1)],Row,Step);
        I:=Step;
        for X:=0 to W-1 do begin
          Color.Red:=Channel(I);
          if Channels>=3 then begin Color.Green:=Channel(I+Stride); Color.Blue:=Channel(I+Stride*2); end
          else begin Color.Green:=Color.Red; Color.Blue:=Color.Red; end;
          if not Odd(Channels) then Color.Alpha:=Channel(I+Step-Stride);
          Image.Colors[X,Y]:=Color;
          Inc(I,Step);
        end;
      end;
      if (Inflate.Read(Kind,1)<>0) or not Data.Finished then raise EReadError.Create('Unexpected PNG data');
      Result:=True;
    finally Inflate.Free; end;
  finally Data.Free; end;
end;
end.
