unit SymbolCatalog;
{ SPDX-License-Identifier: GPL-3.0-or-later }
{$mode objfpc}{$H+}
interface
uses Classes, TeXMacros;
function SymbolPackageAvailable(const Name:string):Boolean;
procedure InstalledSymbolPackages(Dest:TStrings);
procedure ComprehensiveSymbolNames(Dest:TStrings; Packages:TStrings=nil);
procedure PackageSymbolNames(const PackageName:string; Registry:TMacroRegistry; Dest:TStrings);
implementation
uses SysUtils, TeXFileSearch, ZStream, TeXFontData, RegExpr, StrUtils, BundledTeX;
function SymbolPackageAvailable(const Name:string):Boolean;
begin
  Result:=(Name='amssymb') or (Name='amsmath') or
    (((Name='wasysym') or (Name='stmaryrd')) and LoadBundledText(Name+'.tsv',nil)) or (FindTeXFile(Name+'.sty')<>'');
end;
procedure InstalledSymbolPackages(Dest:TStrings);
const Packages='amssymb,wasysym,stmaryrd,latexsym,marvosym,bbding,ifsym,pifont,manfnt,'+
  'textcomp,gensymb,eurosym,esint,mathabx,mathabx-type1, MnSymbol,fdsymbol,stix,stix2,'+
  'tipa,phonetic,adforn,fourier,mathdesign,txfonts,pxfonts,newtxmath,boisik,utfsym';
var Names:TStringList; Name:string;
begin
  Dest.Clear; Names:=TStringList.Create;
  try
    Names.CommaText:=Packages;
    for Name in Names do if SymbolPackageAvailable(Trim(Name)) then Dest.Add(Trim(Name));
  finally Names.Free; end;
end;
function ReadCatalogue(const Path:string):string;
var Data:TGZFileStream;
    Buffer:array[0..4095] of Byte; Count,Total:Integer; Memory:TMemoryStream;
begin
  Result:=''; if not FileExists(Path) then Exit;
  Data:=TGZFileStream.Create(Path,gzopenread); Memory:=TMemoryStream.Create;
  try
    Total:=0;
    repeat
      Count:=Data.Read(Buffer,SizeOf(Buffer)); Inc(Total,Count);
      if Total>2*1024*1024 then Exit; Memory.WriteBuffer(Buffer,Count);
    until Count=0;
    SetLength(Result,Total); if Total>0 then begin Memory.Position:=0; Memory.ReadBuffer(Result[1],Total); end;
  finally Memory.Free; Data.Free; end;
end;
procedure CataloguePackages(const Source:string; Packages:TStrings);
var Maps,Tables,Entries:TRegExpr; Names:TStringList; PackageName,Table,Command,Key:string; Start,Next:Integer;
begin
  Names:=TStringList.Create; Maps:=TRegExpr.Create; Tables:=TRegExpr.Create; Entries:=TRegExpr.Create;
  try
    Packages.Add('\ding=pifont'); Packages.Add('\Pisymbol=pifont'); Packages.Add('\mvchr=marvosym');
    Maps.Expression:='\\newcommand\\([A-Za-z]+)\{\\pkgname\{([^{}]+)\}\}';
    if Maps.Exec(Source) then repeat Names.Values[Maps.Match[1]]:=Maps.Match[2]; until not Maps.ExecNext;
    Names.Values['AMS']:='amssymb';
    Tables.Expression:='\\begin\{symtable\}(?:\[([^\]]+)\])?';
    Entries.Expression:='\\(?:K[A-Za-z]*|X[A-Za-z]*|cmdI)\s*(?:\[[^\]]*\])?\s*\\([A-Za-z]+)';
    if Tables.Exec(Source) then repeat
      Key:=Tables.Match[1]; PackageName:=Names.Values[Key];
      if PackageName='' then Continue;
      Start:=Tables.MatchPos[0]+Tables.MatchLen[0]; Next:=PosEx('\begin{symtable}',Source,Start);
      if Next=0 then Next:=Length(Source)+1;
      Table:=Copy(Source,Start,Next-Start);
      if Entries.Exec(Table) then repeat
        Command:='\'+Entries.Match[1]; Packages.Add(Command+'='+PackageName);
      until not Entries.ExecNext;
    until not Tables.ExecNext;
  finally Entries.Free; Tables.Free; Maps.Free; Names.Free; end;
end;
procedure ComprehensiveSymbolNames(Dest:TStrings; Packages:TStrings);
var Path,Name:string; Lines:TStringList; I,A:Integer; Valid:Boolean;
  procedure NativeSymbols;
  var Registry:TMacroRegistry; Item,PackageName:string;
  begin
    TeXCoreSymbolNames(Dest); Registry:=TMacroRegistry.Create;
    try
      for PackageName in TStringArray.Create('amssymb','wasysym','stmaryrd') do begin
        PackageSymbolNames(PackageName,Registry,Lines);
        for Item in Lines do begin
          Dest.Add(Item);
          if Packages<>nil then Packages.Values[Item]:=PackageName;
        end;
      end;
    finally Registry.Free; end;
  end;
begin
  { The catalogue belongs to the user's TeX distribution; do not retain its
    source or allocate a glyph for every entry. Loading happens on request. }
  Dest.Clear;
  if Dest is TStringList then begin
    TStringList(Dest).CaseSensitive:=True; TStringList(Dest).UseLocale:=False;
    TStringList(Dest).Sorted:=True; TStringList(Dest).Duplicates:=dupIgnore;
  end;
  if Packages<>nil then begin
    Packages.Clear;
    if Packages is TStringList then TStringList(Packages).CaseSensitive:=True;
  end;
  Path:=SearchTeXFile('SYMLIST.gz');
  Lines:=TStringList.Create;
  try
      if FileExists(Path) then Lines.Text:=ReadCatalogue(Path);
      if Lines.Count=0 then begin NativeSymbols; Exit; end;
      for Name in Lines do begin
        if (Length(Name)<2) or (Name[1]<>'\') or (Length(Name)>120) then Continue;
        I:=2; while (I<=Length(Name)) and (Name[I] in ['A'..'Z','a'..'z']) do Inc(I);
        if I=2 then begin if Length(Name)=2 then Dest.Add(Name); Continue; end;
        Valid:=True;
        while I<=Length(Name) do begin
          if Name[I]='*' then begin Inc(I); Continue; end;
          A:=I;
          if Name[I]='{' then ReadTeXGroup(Name,I,'{','}',True)
          else if Name[I]='[' then ReadTeXGroup(Name,I,'[',']',True)
          else begin Valid:=False; Break; end;
          if I=A then begin Valid:=False; Break; end;
        end;
        if Valid then Dest.Add(Name);
      end;
      if Packages<>nil then CataloguePackages(ReadCatalogue(ExtractFilePath(Path)+'source'+DirectorySeparator+'symbols.tex.gz'),Packages);
  finally Lines.Free; end;
end;
procedure PackageSymbolNames(const PackageName:string; Registry:TMacroRegistry; Dest:TStrings);
var Names:TStringList; Name:string; Info:TMacroInfo;
begin
  Dest.Clear;
  if PackageName='amssymb' then begin TeXCoreSymbolNames(Dest,'amssymb.sty'); Exit; end;
  Registry.Load('\documentclass{article}\usepackage{'+PackageName+'}',GetCurrentDir);
  Names:=TStringList.Create;
  try
    Registry.Names(Names);
    for Name in Names do begin
      Info:=Registry.Find(Copy(Name,2,MaxInt));
      if (Info=nil) or (Info.ArgCount<>0) or (Info.Undefined) or (Pos('@',Name)>0) then Continue;
      if (Info.GlyphFont<>'') or (Info.GlyphPlan<>'') or (Info.NativeName<>'') or
        (Info.Expandable and (Info.PackageSource<>'') and
         (ChangeFileExt(ExtractFileName(Info.PackageSource),'')=PackageName)) then Dest.Add(Name);
    end;
  finally Names.Free; end;
end;
end.
