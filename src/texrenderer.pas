unit TeXRenderer;
{ SPDX-License-Identifier: GPL-3.0-or-later }

{$mode objfpc}{$H+}

interface

uses Classes, SysUtils, FPJSON, Math, TeXEditing, TeXProject;

type
  TRenderThread = class(TThread)
  private
    FSource, FDirectory, FEngine,FCompiler,FCompilerArguments: string;
    FBlocks:TStringList;
    FPackages:TPackageUses;
    FProject:TTeXProject;
    FBeforeBody,FAfterBody,FProjectFile:string;
    FCompileSteps:FPJSON.TJSONArray;
    FCommandStart:Integer;
    procedure SaveSnapshot(const Path:string);
    function Run(const ProgramName: string; const Args: array of string; const Directory:string=''; TimeoutMS:Integer=60000): Boolean;
    function CompileSnapshot(const Prefix:string):Boolean;
    procedure ExtractLayout(const Prefix:string);
  protected
    procedure Execute; override;
  public
    PDFOnly,PageLayoutOnly,SyncTeX:Boolean;
    Revision: Integer;
    RenderPasses, DPI, PreviewPage: Integer;
    WorkDir, ErrorText, LogText: string;
    LayoutXML,Positions,BibliographySource:string;
    Images: TStringList;
    property SourceText:string read FSource;
    constructor Create(const Source, Directory, Engine: string; ARevision: Integer);
    { Capture immutable paragraph strings and take ownership of the optional project. }
    procedure UseParagraphs(Blocks:TStrings; Packages:TPackageUses;
      const BeforeBody:string=''; const AfterBody:string=''; Project:TTeXProject=nil; const FileName:string='');
    destructor Destroy; override;
  end;

implementation
uses StrUtils, BufStream, ToolJobs, AddonModel, PreambleModel, ManagedProcess, FormulaRender,
  SourceBuffers, AtomicFiles;

constructor TRenderThread.Create(const Source, Directory, Engine: string; ARevision: Integer);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FSource := Source;
  FDirectory := Directory;
  FEngine := Engine;
  CompilerProfile(Engine,FCompiler,FCompilerArguments);
  FCompileSteps:=ExtensionCompileSteps;
  Revision := ARevision;
  RenderPasses := 2; DPI := 120;
  Images := TStringList.Create;
end;

destructor TRenderThread.Destroy;
  procedure RemoveWorkDirectory(const Directory:string);
  var Entry:TSearchRec; Path:string;
  begin
    if FindFirst(IncludeTrailingPathDelimiter(Directory)+'*',faAnyFile,Entry)=0 then begin
      try repeat
        if (Entry.Name='.') or (Entry.Name='..') then Continue; Path:=IncludeTrailingPathDelimiter(Directory)+Entry.Name;
        if ((Entry.Attr and faDirectory)<>0) and ((Entry.Attr and faSymLink)=0) then RemoveWorkDirectory(Path) else DeleteFile(Path);
      until FindNext(Entry)<>0; finally FindClose(Entry); end;
    end;
    RemoveDir(Directory);
  end;
begin
  inherited Destroy; { Join before releasing files and compilation settings. }
  if WorkDir<>'' then RemoveWorkDirectory(WorkDir);
  FProject.Free; FBlocks.Free; FCompileSteps.Free; Images.Free;
end;

procedure TRenderThread.UseParagraphs(Blocks:TStrings; Packages:TPackageUses;
  const BeforeBody,AfterBody:string; Project:TTeXProject; const FileName:string);
begin
  FProject:=Project; FProjectFile:=FileName;
  FBeforeBody:=BeforeBody; FAfterBody:=AfterBody; FPackages:=Packages;
  FBlocks:=TStringList.Create; FBlocks.Assign(Blocks);
end;

procedure TRenderThread.SaveSnapshot(const Path:string);
var I:Integer; Dest:TFileStream; Buffer:TWriteBufStream;
begin
  if FBlocks=nil then begin SaveTextFile(Path,FSource,False); Exit; end;
  try
    if FProject<>nil then begin
      FPackages:=[];
      for I:=0 to FBlocks.Count-1 do begin
        if Terminated then Exit;
        FBlocks[I]:=FProject.Expanded(FBlocks[I],FProjectFile,FSource);
        FPackages:=FPackages+ScanPackageUses(FBlocks[I]);
      end;
    end;
    Dest:=TFileStream.Create(Path,fmCreate,&600);
    try
      Buffer:=TWriteBufStream.Create(Dest,65536);
      try
        WriteParagraphDocument(Buffer,FSource,FBlocks,FPackages,FBeforeBody,FAfterBody,FEngine,@TThread.CheckTerminated);
      finally Buffer.Free; end;
    finally Dest.Free; end;
  finally
    FreeAndNil(FProject); FreeAndNil(FBlocks); FBeforeBody:=''; FAfterBody:='';
  end;
end;

function TRenderThread.Run(const ProgramName: string; const Args: array of string; const Directory:string; TimeoutMS:Integer): Boolean;
var
  P: TManagedProcess;
  I:Integer; NewBytes:SizeInt;
  SearchPaths:string;
begin
  Result := False;
  if Terminated then Exit;
  P := TManagedProcess.Create(nil);
  try
    P.Executable := FindTool(ProgramName); if P.Executable='' then P.Executable:=ProgramName;
    P.CurrentDirectory := FDirectory;
    if Directory<>'' then P.CurrentDirectory:=Directory;
    for I:=1 to GetEnvironmentVariableCount do P.Environment.Add(GetEnvironmentString(I));
    SearchPaths:=WorkDir+PathSeparator+FDirectory+PathSeparator;
    for I:=0 to FCompileSteps.Count-1 do if FCompileSteps.Objects[I].Get('texInputs','')<>'' then
      SearchPaths:=SearchPaths+FCompileSteps.Objects[I].Get('texInputs','')+PathSeparator;
    P.Environment.Values['TEXINPUTS']:=SearchPaths+GetEnvironmentVariable('TEXINPUTS');
    if (ProgramName='bibtex') or (ProgramName='biber') then begin
      P.Environment.Values['BIBINPUTS']:=FDirectory+PathSeparator+GetEnvironmentVariable('BIBINPUTS');
      P.Environment.Values['BSTINPUTS']:=FDirectory+PathSeparator+GetEnvironmentVariable('BSTINPUTS');
    end;
    for I := Low(Args) to High(Args) do P.Parameters.Add(Args[I]);
    if SameText(FEngine,'lualatex') and (ProgramName=FCompiler) then begin
      P.StartupMarker:='luaotfload | db : Font names database not found';
      P.StartupTimeoutMS:=300000;
    end;
    NewBytes:=P.Capture(LogText,200000,TimeoutMS);
    FCommandStart:=Length(LogText)-NewBytes+1;
    Result := P.ExitStatus = 0;
    if not Result then ErrorText := ProgramName + ' failed. Open the compiler log for details.';
  finally P.Free; end;
end;

function TRenderThread.CompileSnapshot(const Prefix:string):Boolean;
const Extensions:array[0..3] of string=('aux','toc','out','bcf');
var Pass,Minimum,HookIndex,ParameterIndex,Position:Integer; ScriptPath,Location,Marker:string;
    Args,Values:TStringList; Changed:Boolean; Hook,Preparation:TJSONObject; Packages:TPreambleModel;
    HookParameters:array of string; Auxiliary:array[0..High(Extensions)] of string;
  function Compile:Boolean;
  var Parameters:array of string; I,Number:Integer;
  begin
    Values.Values['source']:=Prefix+'preview.tex'; Values.Values['output']:=WorkDir;
    Values.Values['directory']:=FDirectory; Values.Values['engine']:=FEngine;
    Args.Text:=FCompilerArguments;
    if SyncTeX then begin
      for I:=Args.Count-1 downto 0 do
        if (Pos('-synctex=',Args[I])=1) or (Pos('--synctex=',Args[I])=1) then Args.Delete(I)
        else if (Args[I]='-synctex') or (Args[I]='--synctex') then begin
          if (I+1<Args.Count) and TryStrToInt(Args[I+1],Number) then Args.Delete(I+1);
          Args.Delete(I);
        end;
      Args.Insert(0,'-synctex=1');
    end;
    for I:=0 to Args.Count-1 do Args[I]:=ExpandToolText(Args[I],Values);
    SetLength(Parameters,Args.Count); for I:=0 to Args.Count-1 do Parameters[I]:=Args[I];
    Result:=Run(ExpandToolText(FCompiler,Values),Parameters);
  end;
  function ReadAuxiliary:Boolean;
  var Index:Integer; Path,Data:string;
  begin
    Result:=False;
    for Index:=0 to High(Extensions) do begin
      Path:=Prefix+'preview.'+Extensions[Index];
      if FileExists(Path) then Data:=ReadTeXSourceFile(Path) else Data:='';
      if Data<>Auxiliary[Index] then begin Result:=True; Auxiliary[Index]:=Data; end;
    end;
  end;
begin
  Result:=False; Args:=TStringList.Create; Values:=TStringList.Create;
  try
    Minimum:=Max(1,RenderPasses);
    Packages:=nil;
    try
      for HookIndex:=0 to FCompileSteps.Count-1 do begin
        Hook:=FCompileSteps.Objects[HookIndex]; if not (Hook.Find('prepare') is TJSONObject) then Continue;
        if Packages=nil then begin Packages:=TPreambleModel.Create; Packages.Load(FSource); end;
        Preparation:=Hook.Objects['prepare'];
        if Packages.PackageIndex(Preparation.Get('package',''))<0 then Continue;
        if FileExists(IncludeTrailingPathDelimiter(Hook.Get('texInputs',''))+Preparation.Get('styleFile','')) then Continue;
        ScriptPath:=Prefix+'plugin-prepare-'+IntToStr(HookIndex)+'.py';
        SaveTextFile(ScriptPath,Preparation.Get('script',''),False);
        if not Run(Hook.Get('executable',''),[ScriptPath],WorkDir,300000) then Exit;
        Marker:=Preparation.Get('marker',''); Position:=PosEx(Marker,LogText,FCommandStart);
        if (Marker='') or (Position=0) then begin ErrorText:='The plug-in could not locate its TeX package files.'; Exit; end;
        Location:=Copy(LogText,Position+Length(Marker),MaxInt); Position:=Pos(#10,Location); if Position>0 then SetLength(Location,Position-1); Location:=Trim(Location);
        if not FileExists(IncludeTrailingPathDelimiter(Location)+Preparation.Get('styleFile','')) then begin ErrorText:='The plug-in reported an unavailable package directory: '+Location; Exit; end;
        Hook.Strings['texInputs']:=Location; CacheExtensionPath(Hook.Get('pluginID',''),Hook.Get('executable',''),Location);
      end;
    finally Packages.Free; end;
    for Pass:=1 to Max(4,Minimum) do begin
      if not Compile then Exit;
      Changed:=ReadAuxiliary;
      if Pass=1 then begin
        Values.Values['output']:=WorkDir;
        for HookIndex:=0 to FCompileSteps.Count-1 do begin
          Hook:=FCompileSteps.Objects[HookIndex];
          if not FileExists(ExpandToolText(Hook.Get('when',''),Values)) then Continue;
          Args.Clear;
          for ParameterIndex:=0 to Hook.Arrays['arguments'].Count-1 do Args.Add(ExpandToolText(Hook.Arrays['arguments'].Strings[ParameterIndex],Values));
          SetLength(HookParameters,Args.Count); for ParameterIndex:=0 to Args.Count-1 do HookParameters[ParameterIndex]:=Args[ParameterIndex];
          if not Run(Hook.Get('executable',''),HookParameters,ExpandToolText(Hook.Get('directory',WorkDir),Values),EnsureRange(Hook.Get('timeoutMS',60000),1000,600000)) then Exit;
          Minimum:=Max(Minimum,Hook.Get('passes',2));
        end;
        if FileExists(Prefix+'preview.bcf') or (Pos('\bibdata{',Auxiliary[0])>0) then begin
          if FileExists(Prefix+'preview.bcf') then begin
            if not Run('biber',['--input-directory='+WorkDir,'--output-directory='+WorkDir,'preview']) then Exit;
          end else if not Run('bibtex',['preview'],WorkDir) then Exit;
          Minimum:=Max(Minimum,3);
        end;
      end;
      if (Pass>=Minimum) and ((Pass=1) or not Changed) then Break;
    end;
    if FileExists(Prefix+'preview.bbl') then BibliographySource:=ReadTeXSourceFile(Prefix+'preview.bbl');
    Result:=True;
  finally Values.Free; Args.Free; end;
end;

procedure TRenderThread.ExtractLayout(const Prefix:string);
var SavedError:string; F:TFormatSettings;
begin
  SavedError:=ErrorText;
  F:=DefaultFormatSettings; F.DecimalSeparator:='.';
  try
    try
      if FileExists(Prefix+'preview.pstpos') then
        Positions:=ReadTeXSourceFile(Prefix+'preview.pstpos');
      if Run('pdftohtml',['-xml','-hidden','-nomerge','-noroundcoord','-fontfullname','-i',
        '-zoom',FloatToStr(DPI/72,F),Prefix+'preview.pdf',Prefix+'layout.xml']) and
        FileExists(Prefix+'layout.xml') then
        LayoutXML:=ReadTeXSourceFile(Prefix+'layout.xml');
    except { Font/layout extraction is optional; keep a usable preview. } end;
  finally ErrorText:=SavedError; end;
end;

procedure TRenderThread.Execute;
var
  G: TGUID;
  Entry: TSearchRec;
  J, N: Integer;
  Name, Prefix: string;
begin
  try
    if Terminated then Exit;
    CreateGUID(G);
    WorkDir := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'pastex-' + Copy(GUIDToString(G),2,36);
    if not ForceDirectories(WorkDir) then raise Exception.Create('Cannot create preview directory.');
    Prefix := WorkDir + DirectorySeparator;
    SaveSnapshot(Prefix+'preview.tex');
    if Terminated or not CompileSnapshot(Prefix) or PDFOnly then Exit;
    if PageLayoutOnly then begin ExtractLayout(Prefix); Exit; end;
    if PreviewPage>0 then
    begin
      if not Run('pdftoppm', ['-png', '-r', IntToStr(DPI), '-f',IntToStr(PreviewPage),
        '-l',IntToStr(PreviewPage),'-singlefile',Prefix+'preview.pdf',Prefix+'page']) then Exit;
      if FileExists(Prefix+'page.png') then begin Images.Add(Prefix+'page.png'); ExtractLayout(Prefix); end
      else ErrorText:='LaTeX produced no image for this paragraph.';
      Exit;
    end;
    if not Run('pdftoppm', ['-png', '-r', IntToStr(DPI), Prefix + 'preview.pdf', Prefix + 'page']) then Exit;
    if FindFirst(Prefix + 'page-*.png', faAnyFile, Entry) = 0 then
    begin
      repeat
        Name := ChangeFileExt(Entry.Name, '');
        N := StrToIntDef(Copy(Name, 6, MaxInt), 0);
        if N > 0 then
        begin
          while Images.Count < N do Images.Add('');
          Images[N - 1] := Prefix + Entry.Name;
        end;
      until FindNext(Entry) <> 0;
      FindClose(Entry);
    end;
    if Images.Count = 0 then ErrorText := 'LaTeX produced no preview pages.';
    for J := 0 to Images.Count - 1 do
      if Images[J] = '' then ErrorText := 'LaTeX produced an incomplete preview.';
    if ErrorText='' then ExtractLayout(Prefix);
  except
    on E: Exception do ErrorText := E.Message;
  end;
end;

end.
