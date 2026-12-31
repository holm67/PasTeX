unit FigureRasters;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Types, Graphics, PreviewImage;
type
  TFigureRaster=class
  private
    Path,Stamp:string;
    Pixels:TPoint;
    Picture:TPicture;
    Surface:TPreviewSurface;
    Deferred,Failed:Boolean;
  public
    NaturalWidth,NaturalHeight:Double;
    constructor Create(const FileName:string; Destination:TPicture; Preview:TPreviewSurface);
    destructor Destroy; override;
    procedure Prepare(W,H:Integer; Painting:Boolean);
  end;
procedure DeferLargeFigures(Value:Boolean);
function FinishFigureReads:Boolean;
implementation
uses Math, GraphType, FPImage, IntfGraphics, FPReadPNG, FPReadJPEG, FPReadBMP, SourceBuffers, PNGScanlines;
type
  TFigureSampler=class;
  TFigureRead=class(TThread)
    Sampler:TFigureSampler;
    procedure Execute; override;
    destructor Destroy; override;
  end;
  { A decoder writes full-resolution pixels into one row of a smaller image.
    Average premultiplied colors so transparent borders keep their hue. }
  TFigureSampler=class(TFPCustomImage)
  private
    Output:TLazIntfImage;
    Sum:array of record R,G,B,A:Int64; Count:Integer; end;
    Columns,Rows:array of Integer;
    Current:Integer;
    Decoder:TFPCustomImageReader;
    Job:TFigureRead;
    Source:string;
    FullSize:TPoint;
    procedure FinishRow;
  protected
    procedure SetInternalColor(X,Y:Integer; const Value:TFPColor); override;
    procedure SetInternalPixel(X,Y,Value:Integer); override;
    function GetInternalPixel(X,Y:Integer):Integer; override;
  public
    procedure SetSize(AWidth,AHeight:Integer); override;
    constructor CreateFor(Figure:TFigureRaster; W,H:Integer);
    destructor Destroy; override;
    procedure Decode;
    procedure Apply(Figure:TFigureRaster);
  end;
var
  Background:Boolean;
  Worker:TFigureRead;
  Active:TFigureRaster;

constructor TFigureSampler.CreateFor(Figure:TFigureRaster; W,H:Integer);
var Raw:TRawImage;
begin
  inherited Create(0,0);
  Source:=Figure.Path; FullSize:=Figure.Pixels;
  Raw.Init; Raw.Description.Init_BPP32_R8G8B8A8_BIO_TTB(W,H); Raw.CreateData(True);
  Output:=TLazIntfImage.Create(Raw,True);
end;
destructor TFigureSampler.Destroy;
begin Output.Free; inherited Destroy; end;
procedure TFigureSampler.FinishRow;
var I:Integer; C:TFPColor;
begin
  if Current<0 then Exit;
  for I:=0 to High(Sum) do with Sum[I] do if Count>0 then begin
    C:=colTransparent;
    if A>0 then begin
      C.Alpha:=(A+Count div 2) div Count; C.Red:=(R+A div 2) div A;
      C.Green:=(G+A div 2) div A; C.Blue:=(B+A div 2) div A;
    end;
    Output.Colors[I,Current]:=C;
  end;
  FillChar(Sum[0],Length(Sum)*SizeOf(Sum[0]),0);
end;
procedure TFigureSampler.SetInternalColor(X,Y:Integer; const Value:TFPColor);
var I,J:Integer;
begin
  if (X=0) and (Job<>nil) and Job.Terminated then Abort;
  I:=Columns[X]; J:=Rows[Y];
  if (I<0) or (J<0) then Exit;
  if Sum=nil then begin Output.Colors[I,J]:=Value; Exit; end;
  if J<>Current then begin FinishRow; Current:=J; end;
  with Sum[I] do begin
    Inc(R,Int64(Value.Red)*Value.Alpha); Inc(G,Int64(Value.Green)*Value.Alpha);
    Inc(B,Int64(Value.Blue)*Value.Alpha); Inc(A,Value.Alpha); Inc(Count);
  end;
end;
procedure TFigureSampler.SetInternalPixel(X,Y,Value:Integer);
begin SetInternalColor(X,Y,Palette[Value]); end;
function TFigureSampler.GetInternalPixel(X,Y:Integer):Integer;
begin Result:=-1; end;
procedure TFigureSampler.SetSize(AWidth,AHeight:Integer);
  procedure Map(var Values:array of Integer; Count:Integer);
  var I:Integer;
  begin
    if Sum<>nil then
      for I:=0 to High(Values) do Values[I]:=Int64(I)*Count div Length(Values)
    else begin
      { Adam7 revisits rows in seven passes. Select the center sample of
        each output cell without keeping a full source-sized buffer. }
      FillChar(Values[0],SizeOf(Integer)*Length(Values),$FF);
      for I:=0 to Count-1 do Values[(2*Int64(I)+1)*Length(Values) div (2*Count)]:=I;
    end;
  end;
begin
  inherited SetSize(AWidth,AHeight);
  if (Output=nil) or ((AWidth=0) and (AHeight=0)) then Exit;
  if (AWidth<1) or (AHeight<1) or (Max(AWidth,AHeight)>1048576) then
    raise EInvalidGraphic.Create('Invalid figure dimensions');
  if not (Decoder is TFPReaderPNG) or (TFPReaderPNG(Decoder).Interlace=0) then SetLength(Sum,Output.Width);
  SetLength(Columns,AWidth); SetLength(Rows,AHeight);
  Map(Columns,Output.Width); Map(Rows,Output.Height);
end;
procedure TFigureSampler.Decode;
var Stream:TFileStream; Factor:TJPEGScale; Ext:string;
begin
  Current:=-1;
  Stream:=TFileStream.Create(Source,fmOpenRead or fmShareDenyNone);
  try
    Ext:=LowerCase(ExtractFileExt(Source));
    if Ext='.png' then begin
      if ReadPNGScanlines(Stream,Self) then begin FinishRow; Exit; end;
      Stream.Position:=0; Decoder:=TFPReaderPNG.Create;
    end
    else if Ext='.bmp' then Decoder:=TFPReaderBMP.Create
    else begin
      Factor:=jsFullSize;
      while (Factor<jsEighth) and (Output.Width*(2 shl Ord(Factor))<=FullSize.X) and
        (Output.Height*(2 shl Ord(Factor))<=FullSize.Y) do Inc(Factor);
      Decoder:=TFPReaderJPEG.Create; TFPReaderJPEG(Decoder).Scale:=Factor;
    end;
    LoadFromStream(Stream,Decoder);
    FinishRow;
  finally Decoder.Free; Stream.Free; end;
end;
procedure TFigureSampler.Apply(Figure:TFigureRaster);
var Raw:TRawImage;
begin
  Figure.Surface.Clear;
  with Figure.Picture.PNG do begin
    Output.GetRawImage(Raw,True);
    LoadFromRawImage(Raw,True);
  end;
end;
procedure TFigureRead.Execute;
begin
  { The UI owns the bitmap. The worker uses a private stream, decoder and
    pixel buffer and never touches the form or the layout that requested it. }
  if not Terminated then Sampler.Decode;
end;
destructor TFigureRead.Destroy;
begin
  inherited Destroy;
  Sampler.Free;
end;

function RasterDPI(Stream:TStream):TPoint;
var Header:array[0..17] of Byte; N,Kind:Cardinal; X,Y:Double;
begin
  { LCL drops the physical resolution when converting to a widget bitmap. }
  Result:=Point(72,72);
  if Stream.Read(Header,SizeOf(Header))<>SizeOf(Header) then Exit;
  if (Header[0]=$FF) and (Header[1]=$D8) and (Header[2]=$FF) and (Header[3]=$E0) and
    CompareMem(@Header[6],PChar('JFIF'),5) and (Header[13] in [1,2]) then begin
    X:=Header[14]*256+Header[15]; Y:=Header[16]*256+Header[17];
    if Header[13]=2 then begin X:=X*2.54; Y:=Y*2.54; end;
  end else if (Header[0]=$89) and CompareMem(@Header[1],PChar('PNG'),3) then begin
    Stream.Position:=8;
    repeat
      if Stream.Position+12>Stream.Size then Exit;
      N:=BEtoN(Stream.ReadDWord); Kind:=BEtoN(Stream.ReadDWord);
      if (N>Stream.Size-Stream.Position-4) or (Kind=$49444154) then Exit;  { IDAT }
      if (Kind=$70485973) and (N=9) then Break;  { pHYs }
      Stream.Seek(Int64(N)+4,soCurrent);
    until False;
    X:=BEtoN(Stream.ReadDWord)*0.0254; Y:=BEtoN(Stream.ReadDWord)*0.0254;
    if Stream.ReadByte<>1 then Exit;
  end else Exit;
  if (X>=1) and (Y>=1) then Result:=Point(Round(X),Round(Y));
end;
function RasterScale(Width,Height,SourceWidth,SourceHeight:Integer):Double;
begin
  Result:=Min(1,Max(Max(128,Width*2)/SourceWidth,Max(128,Height*2)/SourceHeight));
  Result:=Min(Result,Sqrt(1000000/(Double(SourceWidth)*SourceHeight)));
  Result:=Min(Result,16384/Max(SourceWidth,SourceHeight));
end;
constructor TFigureRaster.Create(const FileName:string; Destination:TPicture; Preview:TPreviewSurface);
var Stream:TFileStream; Ext:string; DPI:TPoint;
begin
  inherited Create;
  Path:=FileName; Picture:=Destination; Surface:=Preview;
  Ext:=LowerCase(ExtractFileExt(Path));
  Stream:=TFileStream.Create(Path,fmOpenRead or fmShareDenyNone);
  try
    DPI:=RasterDPI(Stream); Stream.Position:=0;
    if (Ext='.jpg') or (Ext='.jpeg') then Pixels:=TFPReaderJPEG.ImageSize(Stream)
    else if Ext='.png' then begin
      Stream.Position:=16; Pixels.X:=BEtoN(Stream.ReadDWord); Pixels.Y:=BEtoN(Stream.ReadDWord);
    end else if Ext='.bmp' then begin
      Stream.Position:=14;
      if LEtoN(Stream.ReadDWord)<40 then raise EInvalidGraphic.Create('Invalid bitmap header');
      Pixels.X:=LEtoN(Stream.ReadDWord); Pixels.Y:=Abs(LongInt(LEtoN(Stream.ReadDWord)));
    end else begin
      Picture.LoadFromStreamWithFileExt(Stream,Ext);
      Pixels:=Point(Picture.Width,Picture.Height); Path:='';
    end;
    if (Pixels.X<=0) or (Pixels.Y<=0) or (Max(Pixels.X,Pixels.Y)>1048576) then
      raise EInvalidGraphic.Create('Invalid image dimensions');
    NaturalWidth:=Pixels.X*72.27/DPI.X; NaturalHeight:=Pixels.Y*72.27/DPI.Y;
    Deferred:=Background and (Path<>'') and (Int64(Pixels.X)*Pixels.Y>512*1024);
    if Deferred then Stamp:=PreviewFileStamp(Path);
  finally Stream.Free; end;
end;
destructor TFigureRaster.Destroy;
begin
  if Active=Self then begin Worker.Terminate; Active:=nil; end;
  inherited Destroy;
end;
procedure TFigureRaster.Prepare(W,H:Integer; Painting:Boolean);
var Scale:Double; Sampler:TFigureSampler;
begin
  if Failed or (Path='') or (Deferred<>Painting) then Exit;
  if Deferred and (Worker<>nil) then Exit;
  Scale:=RasterScale(W,H,Pixels.X,Pixels.Y);
  W:=Max(1,Round(Pixels.X*Scale)); H:=Max(1,Round(Pixels.Y*Scale));
  if (Picture.Width>0) and (Picture.Width+1>=W*0.75) and (Picture.Height+1>=H*0.75) then Exit;
  try
    if (Scale>=0.99) and not Deferred then begin
      Surface.Clear; Picture.LoadFromFile(Path); Exit;
    end;
    Sampler:=TFigureSampler.CreateFor(Self,W,H);
    try
      if Deferred and Background then begin
        Worker:=TFigureRead.Create(True);
        Worker.Sampler:=Sampler; Sampler.Job:=Worker; Sampler:=nil;
        Active:=Self;
        try Worker.Start; except Active:=nil; FreeAndNil(Worker); raise; end;
      end else begin Sampler.Decode; Sampler.Apply(Self); end;
    finally Sampler.Free; end;
  except Failed:=True; end;
end;

procedure DeferLargeFigures(Value:Boolean);
begin
  Background:=Value;
  if not Background then begin Active:=nil; FreeAndNil(Worker); end;
end;

function FinishFigureReads:Boolean;
begin
  Result:=(Worker<>nil) and Worker.Finished;
  if not Result then Exit;
  { Request the next image on repaint. Only figures that remain visible
    after scrolling or switching documents compete for the decoder. }
  try
    if Active<>nil then
      try
        Active.Failed:=(Worker.FatalException<>nil) or (PreviewFileStamp(Active.Path)<>Active.Stamp);
        if not Active.Failed then Worker.Sampler.Apply(Active);
      except Active.Failed:=True; end;
  finally Active:=nil; FreeAndNil(Worker); end;
end;
finalization
  DeferLargeFigures(False);
end.
